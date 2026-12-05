#!/usr/bin/env bash

set -euo pipefail

readonly REPOSITORY_URL="https://github.com/estebanhiram/hypr-autoscroll"
readonly PLUGIN_NAME="hypr-autoscroll"
readonly SHELL_PLUGIN_ID="io.github.estebanhiram.hypr-autoscroll"
readonly MINIMUM_OMARCHY_MAJOR=4
readonly CONFIG_ROOT="${HOME}/.config/hypr"
readonly MAIN_CONFIG="${CONFIG_ROOT}/hyprland.lua"
readonly MODULE_CONFIG="${CONFIG_ROOT}/autoscroll.lua"
readonly SENSITIVITY_CONFIG="${CONFIG_ROOT}/autoscroll-sensitivity"
readonly SENSITIVITY_MARKER="# Managed by hypr-autoscroll"
readonly REQUIRE_LINE='require("hypr.autoscroll")'
readonly DEFAULT_SHORTCUT="SUPER + SHIFT + mouse:274"
readonly PREVIOUS_DEFAULT_SHORTCUT="SUPER + A"
readonly BINDING_DESCRIPTION="Toggle middle-button autoscroll"
readonly STATE_DIR="${XDG_STATE_HOME:-${HOME}/.local/state}/hypr-autoscroll"
readonly NOTICE_MARKER="${STATE_DIR}/shortcut-notice-shown"
readonly HYPRPM_CACHE_ROOT="${HYPR_AUTOSCROLL_HYPRPM_CACHE:-/var/cache/hyprpm}"

shortcut=""
shortcut_requested=false
uninstall=false
temporary_file=""

cleanup() {
    if [[ -n "$temporary_file" && -e "$temporary_file" ]]; then
        rm -f -- "$temporary_file"
    fi
}

trap cleanup EXIT

usage() {
    cat <<'EOF'
Usage:
  setup-omarchy.sh [--shortcut "SUPER + SHIFT + mouse:274"]
  setup-omarchy.sh --uninstall

Installs and configures hypr-autoscroll for Omarchy Quattro (version 4 or
newer). Running the setup again updates the managed configuration without
duplicating it.

The default toggle is SUPER + SHIFT + middle click (mouse:274). Running the
setup again keeps a shortcut you chose earlier, and moves the old SUPER + A
default to the new one.
EOF
}

fail() {
    printf 'hypr-autoscroll setup: %s\n' "$*" >&2
    exit 1
}

# "SUPER + SHIFT + mouse:274" -> "Super + Shift + middle click"
describe_shortcut() {
    local part result=""
    local -a parts
    IFS='+' read -ra parts <<<"$1"
    for part in "${parts[@]}"; do
        part="${part#"${part%%[![:space:]]*}"}"
        part="${part%"${part##*[![:space:]]}"}"
        [[ -n "$part" ]] || continue
        case "${part,,}" in
            mouse:272) part="left click" ;;
            mouse:273) part="right click" ;;
            mouse:274) part="middle click" ;;
            *) part="${part,,}" && part="${part^}" ;;
        esac
        result+="${result:+ + }${part}"
    done
    printf '%s\n' "$result"
}

notify() {
    command -v notify-send >/dev/null 2>&1 || return 0
    notify-send --app-name="Hypr Autoscroll" --hint=string:omarchy-glyph:󰍽 "$1" "$2" >/dev/null 2>&1 || true
}

# Succeeds when another Hyprland binding (not ours) already uses the combination.
shortcut_is_bound() {
    local part mask=0 key=""
    local -a parts
    IFS='+' read -ra parts <<<"$1"
    for part in "${parts[@]}"; do
        part="${part//[[:space:]]/}"
        [[ -n "$part" ]] || continue
        case "${part^^}" in
            SUPER | WIN | LOGO | MOD4 | META) mask=$((mask | 64)) ;;
            SHIFT) mask=$((mask | 1)) ;;
            CTRL | CONTROL) mask=$((mask | 4)) ;;
            ALT | MOD1) mask=$((mask | 8)) ;;
            *) key="$part" ;;
        esac
    done

    hyprctl binds -j 2>/dev/null |
        jq -e --argjson mask "$mask" --arg key "$key" --arg ours "$BINDING_DESCRIPTION" '
            any(.[]; .modmask == $mask
                and (.key | ascii_upcase) == ($key | ascii_upcase)
                and (.submap // "") == ""
                and (.description // "") != $ours)
        ' >/dev/null
}

while (($# > 0)); do
    case "$1" in
        --shortcut)
            (($# >= 2)) || fail "--shortcut requires a key combination"
            shortcut="$2"
            shortcut_requested=true
            shift 2
            ;;
        --uninstall)
            uninstall=true
            shift
            ;;
        --help | -h)
            usage
            exit 0
            ;;
        *)
            fail "unknown option: $1"
            ;;
    esac
done

for command in git hyprctl jq omarchy; do
    command -v "$command" >/dev/null 2>&1 || fail "required command not found: ${command}"
done

if ! command -v hyprpm >/dev/null 2>&1; then
    fail "required command not found: hyprpm; recent Hyprland packages no longer bundle it. Install it with 'omarchy pkg add hyprpm' (or 'sudo pacman -S hyprpm') and run the setup again"
fi

omarchy_version="$(omarchy version 2>/dev/null)" || fail "could not determine the Omarchy version"
if [[ "$omarchy_version" =~ ([0-9]+)\. ]]; then
    omarchy_major=$((10#${BASH_REMATCH[1]}))
else
    fail "could not parse Omarchy version: ${omarchy_version}"
fi

((omarchy_major >= MINIMUM_OMARCHY_MAJOR)) ||
    fail "Omarchy Quattro (version 4 or newer) is required; found ${omarchy_version}"

[[ -f "$MAIN_CONFIG" ]] || fail "Omarchy Quattro configuration not found at ${MAIN_CONFIG}"
grep -Fq 'require("default.hypr.omarchy")' "$MAIN_CONFIG" ||
    fail "${MAIN_CONFIG} does not load the Omarchy Quattro Hyprland defaults"

timestamp="$(date +%Y%m%d%H%M%S)-$$"

backup_file() {
    local source_file="$1"
    local backup_file="${source_file}.bak.hypr-autoscroll-${timestamp}"

    cp -- "$source_file" "$backup_file"
    printf 'Backed up %s to %s\n' "$source_file" "$backup_file"
}

remove_require_line() {
    grep -Fxq "$REQUIRE_LINE" "$MAIN_CONFIG" || return 0

    backup_file "$MAIN_CONFIG"
    temporary_file="$(mktemp)"
    awk -v line="$REQUIRE_LINE" '$0 != line' "$MAIN_CONFIG" >"$temporary_file"
    install -m 0644 "$temporary_file" "$MAIN_CONFIG"
    rm -f -- "$temporary_file"
    temporary_file=""
}

remove_sensitivity_config() {
    [[ -f "$SENSITIVITY_CONFIG" ]] || return 0
    grep -Fxq "$SENSITIVITY_MARKER" "$SENSITIVITY_CONFIG" ||
        fail "refusing to remove unmanaged file: ${SENSITIVITY_CONFIG}"

    backup_file "$SENSITIVITY_CONFIG"
    rm -- "$SENSITIVITY_CONFIG"
}

ensure_sensitivity_config() {
    if [[ -e "$SENSITIVITY_CONFIG" ]]; then
        grep -Fxq "$SENSITIVITY_MARKER" "$SENSITIVITY_CONFIG" ||
            fail "refusing to overwrite unmanaged file: ${SENSITIVITY_CONFIG}"
        return 0
    fi

    temporary_file="$(mktemp)"
    printf '%s\n4.00\n' "$SENSITIVITY_MARKER" >"$temporary_file"
    install -m 0644 "$temporary_file" "$SENSITIVITY_CONFIG"
    rm -f -- "$temporary_file"
    temporary_file=""
}

shell_plugin_is_installed() {
    local plugin_list="$1"
    jq -e --arg id "$SHELL_PLUGIN_ID" 'any(.[]; .id == $id and .firstParty == false)' \
        <<<"$plugin_list" >/dev/null
}

install_shell_widget() {
    local plugin_list
    plugin_list="$(omarchy plugin list --json 2>/dev/null || printf '[]')"

    if shell_plugin_is_installed "$plugin_list"; then
        omarchy plugin update "$SHELL_PLUGIN_ID" --yes
    else
        omarchy plugin add "$REPOSITORY_URL" --yes
    fi

    omarchy bar put "$SHELL_PLUGIN_ID" --before omarchy.power
}

remove_shell_widget() {
    local plugin_list
    plugin_list="$(omarchy plugin list --json 2>/dev/null || printf '[]')"
    if shell_plugin_is_installed "$plugin_list"; then
        omarchy plugin remove "$SHELL_PLUGIN_ID" --yes
    fi
}

validate_hyprland() {
    hyprctl reload >/dev/null

    local errors
    errors="$(hyprctl configerrors)"
    if [[ -n "${errors//[[:space:]]/}" ]]; then
        printf '%s\n' "$errors" >&2
        if grep -Fq 'plugin.hypr_autoscroll' <<<"$errors"; then
            fail "the plugin did not load; run 'hyprpm update -f' to rebuild it against your Hyprland, then run the setup again"
        fi
        fail "Hyprland reported configuration errors"
    fi
}

# The ABI string a plugin built with hyprpm's cached headers would report, in
# the same form as `hyprctl version -j`'s abiHash (Hyprland's
# __hyprland_api_get_client_hash: commit plus major.minor of each library).
cached_headers_abi_hash() {
    local version_header="${HYPRPM_CACHE_ROOT}/${USER:-$(id -un)}/headersRoot/include/hyprland/src/version.h"
    [[ -r "$version_header" ]] || return 1

    awk '
        function strip_patch(v) {
            gsub(/"/, "", v)
            if (index(v, ".") > 0) sub(/\.[^.]*$/, "", v)
            return v
        }
        $1 == "#define" && $2 == "GIT_COMMIT_HASH"      { commit = $3; gsub(/"/, "", commit) }
        $1 == "#define" && $2 == "AQUAMARINE_VERSION"   { aq = strip_patch($3) }
        $1 == "#define" && $2 == "HYPRUTILS_VERSION"    { hu = strip_patch($3) }
        $1 == "#define" && $2 == "HYPRGRAPHICS_VERSION" { hg = strip_patch($3) }
        $1 == "#define" && $2 == "HYPRCURSOR_VERSION"   { hc = strip_patch($3) }
        $1 == "#define" && $2 == "HYPRLANG_VERSION"     { hlg = strip_patch($3) }
        END {
            if (commit == "" || aq == "" || hu == "") exit 1
            printf "%s_aq_%s_hu_%s_hg_%s_hc_%s_hlg_%s\n", commit, aq, hu, hg, hc, hlg
        }
    ' "$version_header"
}

# hyprpm only compares the Hyprland commit before reusing its cached headers.
# When a distribution rebuilds the same Hyprland release against newer
# libraries, the headers go stale and every plugin hyprpm builds is refused
# with "Hyprland/header version mismatch". Refresh them when that happened.
headers_refreshed=false
refresh_stale_headers() {
    local running_hash cached_hash
    running_hash="$(hyprctl version -j 2>/dev/null | jq -r '.abiHash // empty' 2>/dev/null || true)"
    [[ -n "$running_hash" ]] || return 0
    cached_hash="$(cached_headers_abi_hash)" || return 0
    [[ "$cached_hash" != "$running_hash" ]] || return 0

    printf "hyprpm's cached Hyprland headers are out of date (%s, running %s); refreshing them.\n" \
        "$cached_hash" "$running_hash"
    if ! hyprpm update -f; then
        hyprpm reload >/dev/null 2>&1 || true
        fail "hyprpm could not refresh its Hyprland headers; run 'hyprpm update -f' and retry"
    fi
    headers_refreshed=true
}

repository_is_installed() {
    local list_output="$1"
    grep -Fq "Repository ${PLUGIN_NAME}" <<<"$list_output"
}

plugin_is_enabled() {
    local list_output="$1"
    awk -v name="$PLUGIN_NAME" '
        /Repository / {
            in_repository = index($0, "Repository " name " ") > 0
        }
        in_repository && /enabled:/ && /true/ {
            found = 1
        }
        END {
            exit !found
        }
    ' <<<"$list_output"
}

if [[ "$uninstall" == true ]]; then
    remove_shell_widget
    remove_require_line

    if [[ -f "$MODULE_CONFIG" ]]; then
        grep -Fq "Managed by hypr-autoscroll" "$MODULE_CONFIG" ||
            fail "refusing to remove unmanaged file: ${MODULE_CONFIG}"
        backup_file "$MODULE_CONFIG"
        rm -- "$MODULE_CONFIG"
    fi

    remove_sensitivity_config
    rm -f -- "$NOTICE_MARKER"
    rmdir -- "$STATE_DIR" 2>/dev/null || true

    list_output="$(hyprpm list 2>/dev/null || true)"
    if repository_is_installed "$list_output"; then
        if plugin_is_enabled "$list_output"; then
            hyprpm disable "$PLUGIN_NAME"
        fi
        hyprpm remove "$PLUGIN_NAME"
        hyprpm reload
    fi

    validate_hyprland
    printf 'hypr-autoscroll was removed from Omarchy.\n'
    exit 0
fi

if [[ -e "$MODULE_CONFIG" ]] &&
    ! grep -Fq "Managed by hypr-autoscroll" "$MODULE_CONFIG"; then
    fail "refusing to overwrite unmanaged file: ${MODULE_CONFIG}"
fi

existing_shortcut=""
if [[ -f "$MODULE_CONFIG" ]]; then
    existing_shortcut="$(awk -F'"' '/^local autoscroll_shortcut = / { print $2; exit }' "$MODULE_CONFIG")"
fi

if [[ "$shortcut_requested" == false ]]; then
    if [[ -n "$existing_shortcut" && "$existing_shortcut" != "$PREVIOUS_DEFAULT_SHORTCUT" ]]; then
        shortcut="$existing_shortcut"
    else
        shortcut="$DEFAULT_SHORTCUT"
    fi
fi

[[ "$shortcut" != *$'\n'* && "$shortcut" != *$'\r'* ]] ||
    fail "shortcut must be a single line"
[[ "$shortcut" != *'"'* && "$shortcut" != *$'\\'* ]] ||
    fail 'shortcut cannot contain quotes or backslashes'
[[ "$shortcut" =~ ^[[:alnum:]_:+\ -]+$ ]] ||
    fail "shortcut contains unsupported characters"

if shortcut_is_bound "$shortcut"; then
    fail "${shortcut} is already bound; choose another combination with --shortcut"
fi

for candidate in "${CONFIG_ROOT}"/*.lua; do
    [[ -e "$candidate" && "$candidate" != "$MODULE_CONFIG" ]] || continue
    if grep -Eq 'hypr_autoscroll|middle_mode' "$candidate"; then
        fail "existing autoscroll configuration found in ${candidate}; remove it before using automated setup"
    fi
done

refresh_stale_headers

list_output="$(hyprpm list 2>/dev/null || true)"
if ! repository_is_installed "$list_output"; then
    if ! hyprpm add "$REPOSITORY_URL"; then
        fail "hyprpm could not install the plugin; run 'hyprpm update' and retry"
    fi
    hyprpm enable "$PLUGIN_NAME"
else
    # A forced header refresh already rebuilt the installed plugin.
    if [[ "$headers_refreshed" == false ]] && ! hyprpm update; then
        hyprpm reload >/dev/null 2>&1 || true
        fail "hyprpm could not update the installed plugin; fix its cache permissions and retry"
    fi

    list_output="$(hyprpm list 2>/dev/null || true)"
    if ! plugin_is_enabled "$list_output"; then
        hyprpm enable "$PLUGIN_NAME"
    fi
fi

if [[ -f "$MODULE_CONFIG" ]]; then
    backup_file "$MODULE_CONFIG"
fi

ensure_sensitivity_config

# The widget's one-time "new default shortcut" notice is only for people who
# update without running setup; setup sends its own notification below.
mkdir -p -- "$STATE_DIR"
touch -- "$NOTICE_MARKER"

temporary_file="$(mktemp)"
cat >"$temporary_file" <<EOF
-- Managed by hypr-autoscroll's Omarchy setup script.
-- Run the setup again with --shortcut to change this value.
local autoscroll_shortcut = "${shortcut}"

local function stored_autoscroll_sensitivity()
  local file = io.open((os.getenv("HOME") or "") .. "/.config/hypr/autoscroll-sensitivity", "r")
  if not file then return 4.0 end

  local sensitivity = 4.0
  for line in file:lines() do
    local value = tonumber(line)
    if value and value >= 0.1 and value <= 100.0 then
      sensitivity = value
      break
    end
  end
  file:close()
  return sensitivity
end

local autoscroll_sensitivity = stored_autoscroll_sensitivity()

hl.config({
  plugin = {
    hypr_autoscroll = {
      direct_activation = false,
      sensitivity = autoscroll_sensitivity,
    },
  },
})

o.bind(autoscroll_shortcut, "Toggle middle-button autoscroll", "hyprctl hypr-autoscroll toggle")

-- Loads the plugin at login and explains how to rebuild it when a Hyprland
-- update left it unloaded. The script ships with the bar widget.
local autoscroll_startup = (os.getenv("HOME") or "") .. "/.config/omarchy/plugins/${SHELL_PLUGIN_ID}/scripts/startup.sh"

hl.on("hyprland.start", function()
  local script = io.open(autoscroll_startup, "r")
  if script then
    script:close()
    hl.exec_cmd("bash '" .. autoscroll_startup .. "' " .. autoscroll_sensitivity)
  else
    hl.exec_cmd("hyprpm reload && hyprctl hypr-autoscroll off && hyprctl hypr-autoscroll sensitivity " .. autoscroll_sensitivity)
  end
end)
EOF
install -m 0644 "$temporary_file" "$MODULE_CONFIG"
rm -f -- "$temporary_file"
temporary_file=""

if ! grep -Fxq "$REQUIRE_LINE" "$MAIN_CONFIG"; then
    backup_file "$MAIN_CONFIG"
    printf '\n%s\n' "$REQUIRE_LINE" >>"$MAIN_CONFIG"
fi

hyprpm reload
validate_hyprland
install_shell_widget

shortcut_label="$(describe_shortcut "$shortcut")"
if [[ -z "$existing_shortcut" ]]; then
    notify "Hypr Autoscroll is installed" "Toggle middle-button autoscroll with ${shortcut_label}."
elif [[ "$existing_shortcut" != "$shortcut" ]]; then
    notify "Hypr Autoscroll shortcut changed" "Toggle middle-button autoscroll with ${shortcut_label} (was $(describe_shortcut "$existing_shortcut"))."
else
    notify "Hypr Autoscroll updated" "Toggle middle-button autoscroll with ${shortcut_label}."
fi

printf 'hypr-autoscroll is ready. Toggle shortcut: %s (%s). Quattro bar widget added.\n' "$shortcut_label" "$shortcut"
