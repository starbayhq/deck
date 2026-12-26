#!/usr/bin/env bash
set -euo pipefail
cd -P "$(dirname "$0")/.."
gui=./tools/run-gui.py
"$gui" --help >/dev/null
check_usage() {
    local rc=0
    "$gui" "$@" 2>/dev/null || rc=$?
    [[ $rc == 2 ]]
}
check_usage
check_usage --
check_usage --browser extra
check_usage --browser -- true
if (( EUID == 0 )); then
    echo 'SKIP disposable GUI and browser tests (require an ordinary user)'
    exit 0
fi

if [[ -x /usr/bin/sway && -x /usr/bin/dbus-daemon ]]; then
    rc=0
    folder=$(DISPLAY=:999 WAYLAND_SOCKET=7 HYPRLAND_INSTANCE_SIGNATURE=private "$gui" -- bash -c '
        set -euo pipefail
        [[ $1 == "two words" && $2 == "\$HOME" && -z $3 ]]
        [[ -z ${DISPLAY+x}${WAYLAND_SOCKET+x}${HYPRLAND_INSTANCE_SIGNATURE+x} ]]
        [[ $HOME == /tmp/deck-gui-* && $HOME == "$XDG_RUNTIME_DIR" && $TMPDIR == "$HOME" ]]
        [[ $(stat -c %a "$HOME") == 700 && -S $HOME/$WAYLAND_DISPLAY && -S $SWAYSOCK ]]
        [[ $DBUS_SESSION_BUS_ADDRESS == "unix:path=$HOME/bus" && -S $HOME/bus ]]
        busctl --address="$DBUS_SESSION_BUS_ADDRESS" list >/dev/null
        swaymsg -r -t get_outputs | jq -e "length == 1 and .[0].rect.width == 1280" >/dev/null
        if command -v wl-copy >/dev/null && command -v wl-paste >/dev/null; then
            printf "private" | wl-copy -f &
            writer=$!
            for i in {1..50}; do
                clip=$(wl-paste -n 2>/dev/null || :)
                [[ $clip == private ]] && break
                sleep .02
            done
            [[ $clip == private ]]
            kill "$writer"
            wait "$writer" || :
        fi
        echo "$HOME"
        exit 17
    ' test 'two words' "\$HOME" '') || rc=$?
    [[ $rc == 17 && -n $folder && ! -e $folder ]]
    python3 -IBS - "$gui" <<'PY'
import subprocess
import sys
from pathlib import Path

with subprocess.Popen([sys.argv[1], "--", "sh", "-c", 'echo "$HOME $$"; exec sleep 10'],
                      stdout=subprocess.PIPE, text=True) as job:
    folder, pid = job.stdout.readline().split()
    job.terminate()
    assert job.wait(timeout=4) == 143
    assert not Path(folder).exists() and not Path("/proc", pid).exists()
PY
    echo "Private compositor, bus, argument forwarding, exit status and interruption cleanup passed."
else
    echo 'SKIP disposable GUI (requires Sway and dbus-daemon)'
fi

if [[ -x /usr/bin/chromium || -x /usr/bin/google-chrome-stable || -x /usr/bin/google-chrome ]]; then
    "$gui" --browser
else
    echo 'SKIP headless browser check (requires Chromium or Chrome)'
fi
