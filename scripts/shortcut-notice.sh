#!/usr/bin/env bash

# Run by the bar widget when it loads. People who update the widget with
# `omarchy plugin update` (instead of re-running the setup script) keep their
# old SUPER + A toggle, so tell them once about the new default and how to
# switch. Setup itself writes the marker, so nobody is told twice.

set -euo pipefail

readonly MODULE_CONFIG="${HOME}/.config/hypr/autoscroll.lua"
readonly STATE_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}/hypr-autoscroll"
readonly MARKER="${STATE_DIR}/shortcut-notice-shown"
readonly PREVIOUS_DEFAULT_SHORTCUT="SUPER + A"
readonly SETUP_SCRIPT="${HOME}/.config/omarchy/plugins/io.github.estebanhiram.hypr-autoscroll/scripts/setup-omarchy.sh"

[[ -f "$MODULE_CONFIG" && ! -e "$MARKER" ]] || exit 0
grep -Fq "Managed by hypr-autoscroll" "$MODULE_CONFIG" || exit 0

current_shortcut="$(awk -F'"' '/^local autoscroll_shortcut = / { print $2; exit }' "$MODULE_CONFIG")"
[[ "$current_shortcut" == "$PREVIOUS_DEFAULT_SHORTCUT" ]] || exit 0

mkdir -p -- "$STATE_DIR"
touch -- "$MARKER"

command -v notify-send >/dev/null 2>&1 || exit 0
notify-send --app-name="Hypr Autoscroll" --hint=string:omarchy-glyph:󰍽 \
    "Hypr Autoscroll: new default shortcut" \
    "Toggle autoscroll with Super + Shift + middle click (Super + A clashes with Omarchy's Select all). To switch, run: bash ${SETUP_SCRIPT/#"$HOME"/\~}" ||
    true
