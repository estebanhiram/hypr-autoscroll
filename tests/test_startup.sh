#!/usr/bin/env bash

set -euo pipefail

PROJECT_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
readonly PROJECT_ROOT
TEST_ROOT="$(mktemp -d)"
readonly TEST_ROOT
readonly MOCK_BIN="${TEST_ROOT}/bin"
readonly NOTIFY_LOG="${TEST_ROOT}/notifications.log"
readonly HYPRCTL_LOG="${TEST_ROOT}/hyprctl.log"
readonly TERMINAL_LOG="${TEST_ROOT}/terminal.log"

cleanup() {
    rm -rf -- "$TEST_ROOT"
}

trap cleanup EXIT

fail() {
    printf 'startup test failed: %s\n' "$*" >&2
    exit 1
}

mkdir -p "$MOCK_BIN"

# notify-send prints MOCK_ACTION, as if the person clicked that action.
cat >"$MOCK_BIN/notify-send" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$NOTIFY_LOG"
[[ -z "${MOCK_ACTION:-}" ]] || printf '%s\n' "$MOCK_ACTION"
MOCK

cat >"$MOCK_BIN/omarchy-launch-floating-terminal-with-presentation" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$TERMINAL_LOG"
MOCK

# hyprpm reload prints MOCK_RELOAD_OUTPUT and "loads" the plugin when MOCK_LOADS=1.
cat >"$MOCK_BIN/hyprpm" <<'MOCK'
#!/usr/bin/env bash
[[ "$1" == reload ]] || exit 2
printf '%s\n' "${MOCK_RELOAD_OUTPUT:-}"
[[ "${MOCK_LOADS:-0}" == 1 ]] && touch "$MOCK_STATE"
exit 0
MOCK

cat >"$MOCK_BIN/hyprctl" <<'MOCK'
#!/usr/bin/env bash
if [[ "$1 $2" == "plugin list" ]]; then
    printf 'Plugin hyprbars by Vaxry:\n'
    [[ -e "$MOCK_STATE" ]] && printf 'Plugin hypr-autoscroll by hypr-autoscroll contributors:\n'
    exit 0
fi
printf '%s\n' "$*" >>"$HYPRCTL_LOG"
MOCK

chmod +x "$MOCK_BIN"/*

# run_startup PATH LOADS RELOAD_OUTPUT [CLICKED_ACTION]
run_startup() {
    rm -f -- "$TEST_ROOT/loaded"
    : >"$NOTIFY_LOG"
    : >"$HYPRCTL_LOG"
    : >"$TERMINAL_LOG"
    env PATH="$1" NOTIFY_LOG="$NOTIFY_LOG" HYPRCTL_LOG="$HYPRCTL_LOG" TERMINAL_LOG="$TERMINAL_LOG" \
        MOCK_STATE="$TEST_ROOT/loaded" MOCK_LOADS="$2" MOCK_RELOAD_OUTPUT="$3" MOCK_ACTION="${4:-}" \
        bash "$PROJECT_ROOT/scripts/startup.sh" 0.50
}

path="${MOCK_BIN}:${PATH}"

# Loads normally: restore state, no notification.
run_startup "$path" 1 "" || fail "exited with an error after a successful load"
[[ ! -s "$NOTIFY_LOG" ]] || fail "notified after a successful load"
grep -Fxq 'hypr-autoscroll off' "$HYPRCTL_LOG" || fail "did not reset middle-button mode"
grep -Fxq 'hypr-autoscroll sensitivity 0.50' "$HYPRCTL_LOG" || fail "did not restore the saved sensitivity"

# Hyprland was updated: hyprpm refuses the stale build.
if run_startup "$path" 0 "✖ headers are not up-to-date, please run hyprpm update."; then
    fail "reported success when the plugin did not load"
fi
grep -Fq 'needs a rebuild' "$NOTIFY_LOG" || fail "did not explain that Hyprland was updated"
grep -Fq 'hyprpm update &amp;&amp; hyprpm reload' "$NOTIFY_LOG" ||
    fail "did not give the markup-escaped rebuild command"
grep -Fq -- '--action=default=' "$NOTIFY_LOG" || fail "clicking the notification does nothing"
[[ ! -s "$HYPRCTL_LOG" ]] || fail "sent plugin commands while it was unloaded"
[[ ! -s "$TERMINAL_LOG" ]] || fail "opened a terminal although the notification was dismissed"

# Clicking the notification, or its button, runs the rebuild in a terminal.
for action in default rebuild; do
    run_startup "$path" 0 "✖ headers are not up-to-date" "$action" || true
    grep -Fxq 'hyprpm update && hyprpm reload' "$TERMINAL_LOG" ||
        fail "the ${action} action did not open a terminal running the rebuild"
done

# Some other load failure.
if run_startup "$path" 0 "✖ something else went wrong"; then
    fail "reported success when the plugin did not load"
fi
grep -Fq 'could not load the plugin' "$NOTIFY_LOG" || fail "did not report a generic load failure"

# hyprpm is not installed.
restricted_bin="${TEST_ROOT}/restricted"
mkdir -p "$restricted_bin"
ln -s "$MOCK_BIN/notify-send" "$MOCK_BIN/hyprctl" \
    "$MOCK_BIN/omarchy-launch-floating-terminal-with-presentation" "$restricted_bin/"
ln -s "$(command -v grep)" "$restricted_bin/grep"
ln -s "$(command -v bash)" "$restricted_bin/bash"
if run_startup "$restricted_bin" 0 ""; then
    fail "reported success without hyprpm"
fi
grep -Fq 'omarchy pkg add hyprpm' "$NOTIFY_LOG" || fail "did not suggest installing hyprpm"
run_startup "$restricted_bin" 0 "" default || true
grep -Fxq 'omarchy pkg add hyprpm && hyprpm update && hyprpm reload' "$TERMINAL_LOG" ||
    fail "clicking did not install hyprpm and rebuild in a terminal"

printf 'Startup tests passed\n'
