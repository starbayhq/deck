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
check_usage --worker /tmp/deck-gui-fixture
if (( EUID == 0 )); then
    echo 'SKIP disposable GUI and browser tests (require an ordinary user)'
    exit 0
fi

rc=0
DBUS_SESSION_BUS_ADDRESS=unix:path=/dev/null/no-bus XDG_RUNTIME_DIR=/dev/null \
    "$gui" -- true 2>/dev/null || rc=$?
[[ $rc == 3 ]]
if ! systemctl --user show -p Version --value >/dev/null 2>&1; then
    echo 'SKIP disposable GUI and browser tests (require a systemd user manager)'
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
import os
import select
import subprocess
import sys
from pathlib import Path

# Leave a grandchild in another session that ignores SIGTERM. Keep both
# fixtures short-lived even when the wrapper under test has a regression.
program = """
import os, select, subprocess, sys
detached = subprocess.Popen(["sh", "-c", 'trap "" TERM; echo $$; exec sleep 20'],
                            start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE)
assert os.getcwd() == sys.argv[1]
print(os.environ["HOME"], os.getpid(), int(detached.stdout.readline()), flush=True)
select.select([sys.stdin], [], [], 15)
sys.exit(17)
"""

def start():
    return subprocess.Popen([sys.argv[1], "--", "python3", "-IBS", "-c", program, os.getcwd()],
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)

def inspect(job):
    assert select.select([job.stdout], [], [], 8)[0]
    folder, pid, detached = job.stdout.readline().split()
    root = Path(folder).parent
    assert os.getsid(int(detached)) == int(detached)
    group = Path("/proc", pid, "cgroup").read_text().strip()
    assert group.endswith("/" + root.name + ".service")
    assert group == Path("/proc", detached, "cgroup").read_text().strip()
    caller = Path("/proc/self/cgroup").read_text().strip()
    if f"/user@{os.getuid()}.service/" in caller:
        assert group.rsplit("/", 1)[0] == caller.rsplit("/", 1)[0]
    return root, Path("/proc", pid), Path("/proc", detached)

with start() as first, start() as second:
    first_paths, second_paths = inspect(first), inspect(second)
    assert first_paths[0] != second_paths[0]
    first.stdin.close()
    assert first.wait(timeout=5) == 17
    assert not any(path.exists() for path in first_paths)
    assert all(path.exists() for path in second_paths) and second.poll() is None
    second.terminate()
    assert second.wait(timeout=5) == 143
    assert not any(path.exists() for path in second_paths)
PY
    echo "Private displays, bus, arguments, exit status and detached worker cleanup across concurrent jobs passed."
else
    echo 'SKIP disposable GUI (requires Sway and dbus-daemon)'
fi

if [[ -x /usr/bin/chromium || -x /usr/bin/google-chrome-stable || -x /usr/bin/google-chrome ]]; then
    "$gui" --browser
else
    echo 'SKIP headless browser check (requires Chromium or Chrome)'
fi
