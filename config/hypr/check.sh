#!/usr/bin/env bash
# Inspect the current session before including either file. Never bind or reload.
set -euo pipefail
preview_notes=false
if [[ ${1:-} == --include-jotdown ]]; then preview_notes=true; shift; fi
if (( $# > 1 )) || [[ $# == 1 && $1 != --json ]]; then
    echo "Usage: $0 [--include-jotdown] [--json]" >&2
    exit 2
fi

fail() {
    echo "$1 Leave the shortcuts unchanged." >&2
    exit 2
}

errors=$(hyprctl configerrors) || fail "Cannot reach Hyprland."
[[ -z ${errors//[[:space:]]/} ]] || fail "Resolve the errors in 'hyprctl configerrors' first."
notes=$(omarchy plugin list --json | jq -r '
    if type != "array" or length == 0 or any(.[]; (.id|type) != "string" or (.enabled|type) != "boolean")
        then error("Incomplete plugin inventory") end |
    any(.[]; .id == "arpitjalan.jotdown" and .enabled == true)
') || fail "Cannot inspect Omarchy plugins."
[[ $notes == true || $notes == false ]] || fail "Cannot inspect Omarchy plugins."
if [[ $preview_notes == true ]]; then notes=true; fi

# Hyprland can report a physical code instead of a key name. Resolve the
# unmodified symbol in the leading layout, including non-QWERTY keyboards.
# Leave terminal input, including the install confirmation, to the caller.
map=$(timeout 3 xkbcli dump-keymap-wayland </dev/null) || fail "Cannot read the Wayland keymap."
codes() {
    LC_ALL=C xkbcli how-to-type --keymap=- --disable-compose --keysym "$1" <<<"$map" |
        awk '$1 ~ /^[0-9]+$/ && $3 == 1 && /[[:space:]]1[[:space:]]+\[[[:space:]]*\]$/ { print $1 }' |
        jq -se 'select(length > 0)'
}
up=$(codes Up) && down=$(codes Down) || fail "The active keyboard layout lacks one or both arrow keys."
j='[]'
if [[ $notes == true ]]; then
    j=$(codes j) || fail "Cannot locate J in the leading layout."
fi

# 68 is Super (64) plus Control (4). Include unnamed bindings and treat
# every match as occupied, even if its description resembles Deck's.
report=$(hyprctl -j binds | jq -Me --argjson up "$up" --argjson down "$down" \
    --argjson j "$j" --argjson notes "$notes" '
    def occupied($key; $codes):
        any(.[];
            (.modmask == 68 or .ignore_mods == true) and
            ((.key | split("+") | last // "" | gsub("\\s"; "") | ascii_upcase) as $name |
                .keycode as $code |
                .catch_all == true or $name == $key or
                any($codes[]; . == $code or "CODE:\(.)" == $name)));
    def check($name; $codes):
        if occupied($name; $codes) then $name else empty end;
    def choice($keys; $taken):
        {keys: $keys, status: (if $taken == [] then "available" else "conflict" end), occupied: $taken};
    if type != "array" or length == 0 or
        any(.[]; (.modmask|type) != "number" or (.key|type) != "string" or
            (.keycode|type) != "number")
    then error("Incomplete binding inventory") end |
    {
        volume: choice("Super+Ctrl+↑ / ↓"; [check("UP"; $up), check("DOWN"; $down)]),
        jotdown: (if $notes then choice("Super+Ctrl+J"; [check("J"; $j)])
                  else {keys:"Super+Ctrl+J", status:"skip", reason:"JotDown is not enabled"} end)
    }
') || fail "Cannot inspect effective shortcuts."
[[ -n $report ]] || fail "Empty binding inventory."

if [[ ${1:-} == --json ]]; then
    printf '%s\n' "$report"
else
    jq -r 'to_entries[] |
        if .value.status == "available" then "\(.value.keys) is available for \(.key).lua."
        elif .value.status == "skip" then "Skip \(.key).lua. \(.value.reason)."
        else "Skip \(.key).lua. Already using Super+Ctrl+\(.value.occupied | join(", Super+Ctrl+"))."
        end' <<<"$report"
fi
jq -e 'all(.[]; .status != "conflict")' <<<"$report" >/dev/null
