#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
readonly PROJECT_ROOT
TEST_ROOT="$(mktemp -d)"
readonly TEST_ROOT
readonly TEST_HOME="${TEST_ROOT}/home"
readonly MOCK_BIN="${TEST_ROOT}/bin"
readonly MOCK_STATE="${TEST_ROOT}/state"
readonly MOCK_LOG="${TEST_ROOT}/commands.log"

cleanup() {
    rm -rf -- "$TEST_ROOT"
}

trap cleanup EXIT

fail() {
    printf 'setup test failed: %s\n' "$*" >&2
    exit 1
}

mkdir -p "$TEST_HOME/.config/hypr" "$MOCK_BIN" "$MOCK_STATE"

cat >"$TEST_HOME/.config/hypr/hyprland.lua" <<'EOF'
require("default.hypr.omarchy")
require("hypr.bindings")
EOF

cat >"$MOCK_BIN/hyprpm" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf 'hyprpm %s\n' "$*" >>"${MOCK_LOG}"

case "${1:-}" in
    list)
        if [[ -e "${MOCK_STATE}/installed" ]]; then
            printf 'Repository hypr-autoscroll (by test)\n'
            if [[ -e "${MOCK_STATE}/enabled" ]]; then
                printf 'enabled: true\n'
            else
                printf 'enabled: false\n'
            fi
        fi
        ;;
    add)
        touch "${MOCK_STATE}/installed"
        ;;
    enable)
        touch "${MOCK_STATE}/enabled"
        ;;
    disable)
        rm -f "${MOCK_STATE}/enabled"
        ;;
    remove)
        rm -f "${MOCK_STATE}/installed"
        ;;
    update)
        [[ -e "${MOCK_STATE}/installed" ]] || exit 2
        ;;
    reload) ;;
    *) exit 2 ;;
esac
EOF

cat >"$MOCK_BIN/hyprctl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf 'hyprctl %s\n' "$*" >>"${MOCK_LOG}"

case "${1:-}" in
    reload) printf 'ok\n' ;;
    configerrors) ;;
    binds)
        if [[ -e "${MOCK_STATE}/binds.json" ]]; then
            cat "${MOCK_STATE}/binds.json"
        else
            printf '[]\n'
        fi
        ;;
    *) exit 2 ;;
esac
EOF

cat >"$MOCK_BIN/notify-send" <<'EOF'
#!/usr/bin/env bash
printf 'notify-send %s\n' "$*" >>"${MOCK_LOG}"
EOF

cat >"$MOCK_BIN/omarchy" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

printf 'omarchy %s\n' "$*" >>"${MOCK_LOG}"

case "${1:-}" in
    version)
        printf '%s\n' "${MOCK_OMARCHY_VERSION}"
        ;;
    menu)
        [[ "${2:-}" == "keybindings" && "${3:-}" == "--print" ]] || exit 2
        ;;
    plugin)
        case "${2:-}" in
            list)
                if [[ -e "${MOCK_STATE}/shell-installed" ]]; then
                    if [[ -e "${MOCK_STATE}/shell-enabled" ]]; then
                        enabled=true
                    else
                        enabled=false
                    fi
                    printf '[{"id":"io.github.estebanhiram.hypr-autoscroll","enabled":%s,"firstParty":false}]\n' "$enabled"
                else
                    printf '[]\n'
                fi
                ;;
            add)
                touch "${MOCK_STATE}/shell-installed"
                ;;
            update)
                [[ -e "${MOCK_STATE}/shell-installed" ]] || exit 2
                ;;
            remove)
                rm -f "${MOCK_STATE}/shell-installed" "${MOCK_STATE}/shell-enabled"
                ;;
            *) exit 2 ;;
        esac
        ;;
    bar)
        [[ "${2:-}" == "put" && "${3:-}" == "io.github.estebanhiram.hypr-autoscroll" ]] || exit 2
        [[ -e "${MOCK_STATE}/shell-installed" ]] || exit 2
        touch "${MOCK_STATE}/shell-enabled"
        ;;
    *) exit 2 ;;
esac
EOF

chmod +x "$MOCK_BIN/hyprpm" "$MOCK_BIN/hyprctl" "$MOCK_BIN/omarchy" "$MOCK_BIN/notify-send"

run_setup() {
    env -u XDG_STATE_HOME HOME="$TEST_HOME" \
        PATH="${MOCK_BIN}:${PATH}" \
        MOCK_LOG="$MOCK_LOG" \
        MOCK_STATE="$MOCK_STATE" \
        MOCK_OMARCHY_VERSION="${MOCK_OMARCHY_VERSION:-4.0.2-1}" \
        bash "$PROJECT_ROOT/scripts/setup-omarchy.sh" "$@"
}

if MOCK_OMARCHY_VERSION="3.8.4-1" run_setup 2>/dev/null; then
    fail "pre-Quattro Omarchy version was accepted"
fi
[[ ! -e "$MOCK_STATE/installed" ]] || fail "version check happened after plugin installation"

restricted_bin="${TEST_ROOT}/bin-without-hyprpm"
mkdir -p "$restricted_bin"
ln -s -- "$(command -v git)" "$restricted_bin/git"
ln -s -- "$(command -v jq)" "$restricted_bin/jq"
ln -s -- "$MOCK_BIN/hyprctl" "$restricted_bin/hyprctl"
ln -s -- "$MOCK_BIN/omarchy" "$restricted_bin/omarchy"

if missing_output="$(env HOME="$TEST_HOME" PATH="$restricted_bin" "$(command -v bash)" "$PROJECT_ROOT/scripts/setup-omarchy.sh" 2>&1)"; then
    fail "setup ran without hyprpm"
fi
grep -Fq 'omarchy pkg add hyprpm' <<<"$missing_output" ||
    fail "missing hyprpm did not suggest installing the package"
[[ ! -e "$MOCK_STATE/installed" ]] || fail "hyprpm check happened after plugin installation"

run_setup --shortcut "SUPER + ALT + A"

module="$TEST_HOME/.config/hypr/autoscroll.lua"
main_config="$TEST_HOME/.config/hypr/hyprland.lua"
sensitivity_config="$TEST_HOME/.config/hypr/autoscroll-sensitivity"

[[ -f "$module" ]] || fail "managed module was not created"
grep -Fq 'local autoscroll_shortcut = "SUPER + ALT + A"' "$module" ||
    fail "requested shortcut was not written"
grep -Fq 'hl.exec_cmd("hyprpm reload && hyprctl hypr-autoscroll off && hyprctl hypr-autoscroll sensitivity " .. autoscroll_sensitivity)' "$module" ||
    fail "startup reload and state initialization hook was not written"
grep -Fq 'sensitivity = autoscroll_sensitivity' "$module" ||
    fail "persisted sensitivity was not loaded"
grep -Fq 'o.bind(autoscroll_shortcut, "Toggle middle-button autoscroll", "hyprctl hypr-autoscroll toggle")' "$module" ||
    fail "stable hyprctl shortcut was not written"
grep -Fxq '# Managed by hypr-autoscroll' "$sensitivity_config" ||
    fail "managed sensitivity configuration was not created"
[[ "$(grep -Fxc 'require("hypr.autoscroll")' "$main_config")" -eq 1 ]] ||
    fail "module require was not added exactly once"
[[ -e "$MOCK_STATE/installed" && -e "$MOCK_STATE/enabled" ]] ||
    fail "plugin was not installed and enabled"
[[ -e "$MOCK_STATE/shell-installed" && -e "$MOCK_STATE/shell-enabled" ]] ||
    fail "Quattro shell widget was not installed and enabled"
grep -Fq 'hyprpm add https://github.com/estebanhiram/hypr-autoscroll' "$MOCK_LOG" ||
    fail "canonical GitHub repository was not installed"

run_setup --shortcut "SUPER + ALT + S"

grep -Fq 'local autoscroll_shortcut = "SUPER + ALT + S"' "$module" ||
    fail "rerun did not update shortcut"
[[ "$(grep -Fxc 'require("hypr.autoscroll")' "$main_config")" -eq 1 ]] ||
    fail "rerun duplicated module require"
[[ "$(grep -Fc 'hyprpm add ' "$MOCK_LOG")" -eq 1 ]] ||
    fail "rerun attempted to add repository again"
[[ "$(grep -Fc 'hyprpm enable ' "$MOCK_LOG")" -eq 1 ]] ||
    fail "rerun attempted to enable plugin again"
[[ "$(grep -Fc 'hyprpm update' "$MOCK_LOG")" -eq 1 ]] ||
    fail "rerun did not update the installed plugin"
[[ "$(grep -Fc 'omarchy plugin add ' "$MOCK_LOG")" -eq 1 ]] ||
    fail "rerun attempted to add shell plugin again"
[[ "$(grep -Fc 'omarchy plugin update ' "$MOCK_LOG")" -eq 1 ]] ||
    fail "rerun did not update the installed shell plugin"

run_setup

grep -Fq 'local autoscroll_shortcut = "SUPER + ALT + S"' "$module" ||
    fail "rerun without --shortcut replaced a custom shortcut"

sed -i 's/^local autoscroll_shortcut = .*/local autoscroll_shortcut = "SUPER + A"/' "$module"
: >"$MOCK_LOG"
run_setup

grep -Fq 'local autoscroll_shortcut = "SUPER + SHIFT + mouse:274"' "$module" ||
    fail "old SUPER + A default was not moved to the new default"
grep -Fq 'Super + Shift + middle click (was Super + A)' "$MOCK_LOG" ||
    fail "shortcut change notification was not sent"

cat >"$MOCK_STATE/binds.json" <<'EOF'
[
  {"modmask": 65, "key": "mouse:274", "submap": "", "description": "Toggle middle-button autoscroll"},
  {"modmask": 65, "key": "Q", "submap": "", "description": "Calculator"}
]
EOF

run_setup >/dev/null ||
    fail "the plugin's own binding was reported as a conflict"

if run_setup --shortcut "SUPER + SHIFT + Q" 2>/dev/null; then
    fail "a shortcut used by another binding was accepted"
fi
grep -Fq 'local autoscroll_shortcut = "SUPER + SHIFT + mouse:274"' "$module" ||
    fail "rejected shortcut changed the module"
rm -f "$MOCK_STATE/binds.json"

run_setup --uninstall

[[ ! -e "$module" ]] || fail "managed module was not removed"
[[ ! -e "$sensitivity_config" ]] || fail "managed sensitivity configuration was not removed"
! grep -Fq 'require("hypr.autoscroll")' "$main_config" ||
    fail "module require was not removed"
[[ ! -e "$MOCK_STATE/installed" ]] || fail "hyprpm repository was not removed"
[[ ! -e "$MOCK_STATE/shell-installed" ]] || fail "Quattro shell widget was not removed"

run_setup --uninstall

: >"$MOCK_LOG"
run_setup

grep -Fq 'local autoscroll_shortcut = "SUPER + SHIFT + mouse:274"' "$module" ||
    fail "fresh install did not use the new default shortcut"
grep -Fq 'Hypr Autoscroll is installed' "$MOCK_LOG" ||
    fail "install notification was not sent"

run_setup --uninstall

printf 'Omarchy setup tests passed\n'
