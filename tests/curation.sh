#!/usr/bin/env bash
# Check the public selection in isolation. Do not load a user's app settings.
set -euo pipefail
export LC_ALL=C # In other languages a-z can include é.
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp" XDG_CONFIG_HOME="$tmp/config" XDG_CACHE_HOME="$tmp/cache"
export XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data"
unset DISPLAY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS HYPRLAND_INSTANCE_SIGNATURE

# The list is data, never shell input. Flag overlaps for the next Omarchy review.
declare -A packages=()
while IFS= read -r name || [[ -n $name ]]; do
    [[ -z $name || $name == '#'* ]] && continue
    if [[ ! $name =~ ^[a-z0-9][a-z0-9+._-]*$ || -n ${packages[$name]+set} ]]; then
        echo "Invalid or duplicate package: $name" >&2
        exit 1
    fi
    packages[$name]=1
done < <(cat flight-kit/packages.list flight-kit/dev/packages.list)
for name in ghostty zed omazed mpv github-cli lazydocker; do
    [[ -n ${packages[$name]+set} ]] || { echo "Missing $name" >&2; exit 1; }
done
if command -v omarchy >/dev/null && command -v pacman >/dev/null; then
    OMARCHY_PATH=/usr/share/omarchy omarchy pkg defaults x86 >"$tmp/base"
    grep -Fxq jq "$tmp/base" || { echo "Incomplete Omarchy inventory" >&2; exit 1; }
    for name in "${!packages[@]}"; do
        if grep -Fxq "$name" "$tmp/base"; then
            echo "Review $name, now included upstream" >&2
            exit 1
        fi
    done
    pacman -Si -- "${!packages[@]}" >/dev/null
    echo "Package selection checked against x86 defaults and local repository metadata."
else
    echo "SKIP Omarchy package comparison (omarchy or pacman unavailable)"
fi

# Only the small reviewed Zed preference subset belongs here.
jq -e 'keys == ["collaboration_panel","debugger","diff_view_style","project_panel"]
    and .diff_view_style == "unified" and .project_panel == {"dock":"left"}
    and .collaboration_panel == {"button":false} and .debugger == {"button":false}' \
    flight-kit/zed/settings.json >/dev/null

# Record the declarations without a compositor, plugin or running session.
lua - <<'LUA'
local keys = {}
o = { bind = function(chord, label, action, options)
    assert(not keys[chord], "duplicate binding " .. chord)
    keys[chord] = { action = action, options = options }
end }
dofile("config/hypr/volume.lua")
assert(keys["SUPER + CTRL + UP"].action.audio == "raise")
assert(keys["SUPER + CTRL + DOWN"].action.audio == "lower")
assert(keys["SUPER + CTRL + UP"].options.repeating and keys["SUPER + CTRL + DOWN"].options.repeating)
assert(keys["SUPER + CTRL + UP"].options.submap_universal and keys["SUPER + CTRL + DOWN"].options.submap_universal)
local n = 0
for _ in pairs(keys) do n = n + 1 end
assert(n == 2, "unexpected binding")
LUA
echo "Zed preferences and shortcut declarations passed."

if command -v ghostty >/dev/null; then
    ghostty +validate-config --config-file="$PWD/flight-kit/ghostty/deck.conf"
    # Follow the same include order as the first personal edit in config/README.md.
    terminal="$XDG_CONFIG_HOME/ghostty"
    mkdir -p "$terminal"
    cp flight-kit/ghostty/deck.conf "$terminal/"
    cat >"$terminal/config" <<'GHOSTTY'
font-size = 9
background = #1e282b
config-file = "deck.conf"
config-file = ?"config.user"
GHOSTTY
    check_size() {
        ghostty +show-config --changes-only=false >"$tmp/effective"
        grep -Fxq "font-size = $1" "$tmp/effective"
        grep -Fxq 'background = #1e282b' "$tmp/effective"
    }
    check_size 12
    echo 'font-size = 14' >"$terminal/config.user"
    check_size 14
    rm "$terminal/config.user"
    check_size 12
    echo "Ghostty config, personal override and restoration passed."
else
    echo "SKIP Ghostty validation (ghostty unavailable)"
fi

if command -v mpv >/dev/null; then
    # mpv can exit successfully after a config parse error. Check diagnostics too.
    printf 'P6\n1 1\n255\n\0\0\0' >"$tmp/frame.ppm"
    sed -E 's/^# (save-position-on-quit|watch-later-options)=/\1=/' flight-kit/mpv/deck.conf >"$tmp/resume.conf"
    for config in "$PWD/flight-kit/mpv/deck.conf" "$tmp/resume.conf"; do
        if ! mpv --no-config --load-scripts=no --vo=null --ao=null --msg-level=all=error \
            --include="$config" --keep-open=no --image-display-duration=0.01 --frames=1 "$tmp/frame.ppm" \
            >"$tmp/mpv.log" 2>&1 || [[ -s $tmp/mpv.log ]]; then
            cat "$tmp/mpv.log" >&2
            exit 1
        fi
    done
    echo "mpv one-frame playback passed with and without optional resume."
else
    echo "SKIP mpv validation (mpv unavailable)"
fi
