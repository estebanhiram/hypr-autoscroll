#!/usr/bin/env bash

# Run at Hyprland startup by the setup's ~/.config/hypr/autoscroll.lua. Loads the
# plugin with hyprpm and restores its saved state. Omarchy updates do not
# rebuild hyprpm plugins, so after a Hyprland update the plugin stays unloaded
# until `hyprpm update` runs. That needs sudo, which a login hook cannot ask
# for, so tell the person exactly what to run instead of failing silently.

set -uo pipefail

readonly PLUGIN_NAME="hypr-autoscroll"
readonly SENSITIVITY="${1:-}"

notify() {
    command -v notify-send >/dev/null 2>&1 || return 0
    notify-send --app-name="Hypr Autoscroll" --icon=input-mouse --urgency=critical "$1" "$2" >/dev/null 2>&1 || true
}

plugin_loaded() {
    hyprctl plugin list 2>/dev/null | grep -Fq "Plugin ${PLUGIN_NAME} by"
}

if ! command -v hyprpm >/dev/null 2>&1; then
    notify "Hypr Autoscroll is not loaded" \
        "hyprpm is not installed. In a terminal, run: omarchy pkg add hyprpm && hyprpm update && hyprpm reload"
    exit 1
fi

reload_output="$(hyprpm reload 2>&1)"

if plugin_loaded; then
    hyprctl "$PLUGIN_NAME" off >/dev/null
    if [[ -n "$SENSITIVITY" ]]; then
        hyprctl "$PLUGIN_NAME" sensitivity "$SENSITIVITY" >/dev/null
    fi
    exit 0
fi

if grep -Eqi 'not up-to-date|mismatch' <<<"$reload_output"; then
    notify "Hypr Autoscroll needs a rebuild" \
        "Hyprland was updated, so the plugin has to be rebuilt for it. In a terminal, run: hyprpm update && hyprpm reload"
else
    notify "Hypr Autoscroll is not loaded" \
        "hyprpm could not load the plugin. In a terminal, run: hyprpm update && hyprpm reload"
fi
exit 1
