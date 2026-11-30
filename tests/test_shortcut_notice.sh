#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
readonly PROJECT_ROOT
TEST_ROOT="$(mktemp -d)"
readonly TEST_ROOT
readonly TEST_HOME="${TEST_ROOT}/home"
readonly MOCK_BIN="${TEST_ROOT}/bin"
readonly MOCK_LOG="${TEST_ROOT}/notifications.log"
readonly MODULE="${TEST_HOME}/.config/hypr/autoscroll.lua"
readonly MARKER="${TEST_HOME}/.local/state/hypr-autoscroll/shortcut-notice-shown"

cleanup() {
    rm -rf -- "$TEST_ROOT"
}

trap cleanup EXIT

fail() {
    printf 'shortcut notice test failed: %s\n' "$*" >&2
    exit 1
}

mkdir -p "$TEST_HOME/.config/hypr" "$MOCK_BIN"
: >"$MOCK_LOG"

cat >"$MOCK_BIN/notify-send" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${MOCK_LOG}"
EOF
chmod +x "$MOCK_BIN/notify-send"

run_notice() {
    env -u XDG_STATE_HOME HOME="$TEST_HOME" PATH="${MOCK_BIN}:${PATH}" MOCK_LOG="$MOCK_LOG" \
        bash "$PROJECT_ROOT/scripts/shortcut-notice.sh"
}

write_module() {
    printf '%s\n' "-- Managed by hypr-autoscroll's Omarchy setup script." \
        "local autoscroll_shortcut = \"$1\"" >"$MODULE"
}

run_notice
[[ ! -s "$MOCK_LOG" ]] || fail "notified without a managed module"

write_module "SUPER + ALT + S"
run_notice
[[ ! -s "$MOCK_LOG" ]] || fail "notified someone using a custom shortcut"
[[ ! -e "$MARKER" ]] || fail "marked a custom shortcut as notified"

write_module "SUPER + A"
run_notice
grep -Fq 'Super + Shift + middle click' "$MOCK_LOG" ||
    fail "did not announce the new default to someone on SUPER + A"
[[ -e "$MARKER" ]] || fail "did not remember that the notice was shown"

run_notice
[[ "$(wc -l <"$MOCK_LOG")" -eq 1 ]] || fail "notified more than once"

printf 'Shortcut notice tests passed\n'
