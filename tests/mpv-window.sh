#!/usr/bin/env bash
# Optional floating-window test. Use an isolated Wayland display and software rendering.
set -euo pipefail
cd "$(dirname "$0")/.."
env -i PATH=/usr/bin:/bin WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_HEADLESS_OUTPUTS=1 \
    DBUS_SESSION_BUS_ADDRESS=disabled: DBUS_SYSTEM_BUS_ADDRESS=disabled: \
    bash -s "$PWD/flight-kit/mpv/deck.conf" <<'TEST'
set -euo pipefail
for tool in sway swaymsg mpv ffmpeg socat jq; do
    command -v "$tool" >/dev/null || { echo "SKIP mpv windows ($tool unavailable)"; exit 0; }
done
if (( EUID == 0 )); then
    echo "SKIP mpv windows (Sway requires an unprivileged user)"
    exit 0
fi

config=$1
tmp=$(mktemp -d)
cleanup() {
    for pid in ${player:-} ${compositor:-}; do
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    done
    rm -rf -- "$tmp"
}
trap cleanup EXIT
export HOME="$tmp" XDG_RUNTIME_DIR="$tmp"
cd "$tmp"
cat >sway.conf <<'SWAY'
xwayland disable
swaybg_command -
output * mode 1280x720
for_window [app_id="mpv"] floating enable, border none
SWAY
sway -c "$tmp/sway.conf" &
compositor=$!
export SWAYSOCK="$tmp/sway-ipc.$UID.$compositor.sock"
for i in {1..100}; do
    for display in "$tmp"/wayland-*; do
        [[ -S $SWAYSOCK && -S $display ]] && break 2
    done
    kill -0 "$compositor" 2>/dev/null || break
    sleep .05
done
[[ -S $SWAYSOCK && -S $display ]] || { echo "Headless Sway did not start" >&2; exit 1; }
export WAYLAND_DISPLAY="$display"
swaymsg -r -t get_outputs | jq -e '.[0].rect | .width == 1280 and .height == 720' >/dev/null

check_clip() {
    local size=$1 expected=$2 actual held=false
    ffmpeg -nostdin -loglevel error -f lavfi -i "color=s=$size:r=12:d=0.25" -c:v mpeg4 "$size.mp4"
    mpv --no-config --load-scripts=no --no-audio --vo=wlshm --msg-level=all=error \
        --include="$config" --input-ipc-server="$tmp/$size.sock" "$size.mp4" &
    player=$!
    for i in {1..100}; do
        if [[ -S $size.sock ]] && echo '{"command":["get_property","eof-reached"]}' |
            socat -T1 - "UNIX-CONNECT:$tmp/$size.sock" | jq -e '.data == true' >/dev/null; then
            held=true
            break
        fi
        kill -0 "$player" 2>/dev/null || break
        sleep .05
    done
    [[ $held == true ]] || { echo "mpv did not hold the last frame of $size" >&2; exit 1; }
    actual=$(swaymsg -r -t get_tree | jq -r --argjson pid "$player" '
        .. | objects | select(.type == "floating_con" and .pid == $pid)
        | .window_rect | "\(.width)x\(.height)"')
    [[ $actual == "$expected" ]] || { echo "Expected $expected for $size, got ${actual:-no window}" >&2; exit 1; }
    echo "mpv $size → $actual, final frame held."
    kill "$player"
    wait "$player" || true
    unset player
}
check_clip 1920x1080 1024x576
check_clip 1920x960 1024x512
check_clip 1600x1200 768x576
check_clip 320x180 320x180
TEST
