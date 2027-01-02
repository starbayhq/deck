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
check_usage --checkpoint
check_usage --screenshot
check_usage --screenshot-on-failure image.png --
check_usage --high 1G --max 2G -- true
check_usage --seconds 0 --browser
check_usage --seconds 1 --seconds 2 -- true
check_usage --gpu /dev/dri/card0 -- true
check_usage --gpu /dev/dri/renderD128 --browser
if (( EUID == 0 )); then
    echo 'SKIP disposable GUI and browser tests (require an ordinary user)'
    exit 0
fi

rc=0
DBUS_SESSION_BUS_ADDRESS=unix:path=/dev/null/no-bus XDG_RUNTIME_DIR=/dev/null \
    "$gui" -- true 2>/dev/null || rc=$?
[[ $rc == 3 ]]
rc=0
"$gui" --gpu /dev/dri/renderD999 -- true 2>/dev/null || rc=$?
[[ $rc == 3 ]]
if ! systemctl --user show -p Version --value >/dev/null 2>&1; then
    echo 'SKIP disposable GUI and browser tests (require a systemd user manager)'
    exit 0
fi

out=$(mktemp -d)
trap 'rm -rf -- "$out"' EXIT
png() {
    [[ -f $1 && ! -L $1 && $(stat -c %a "$1") == 600 ]]
    python3 -IBS - "$@" <<'PY'
from pathlib import Path
import struct
import sys
data = Path(sys.argv[1]).read_bytes()
assert data.startswith(b"\x89PNG\r\n\x1a\n") and data[-8:-4] == b"IEND"
if len(sys.argv) > 2:
    assert struct.unpack(">II", data[16:24]) == tuple(map(int, sys.argv[2:]))
PY
}
mkdir -m755 "$out/shared"
ln -s "$out" "$out/link"
ln -s "$out/missing" "$out/broken.png"
echo keep >"$out/before.png"
for file in shared/test.png link/test.png broken.png before.png bad.jpg; do
    rc=0
    "$gui" --screenshot "$out/$file" -- touch "$out/started" 2>/dev/null || rc=$?
    [[ $rc == 3 && ! -e $out/started ]]
done
[[ $(<"$out/before.png") == keep && -L $out/broken.png && ! -e $out/missing ]]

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

def start(*options):
    return subprocess.Popen([sys.argv[1], *options, "--", "python3", "-IBS", "-c", program, os.getcwd()],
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

with start("--seconds", "30") as first, start() as second:
    first_paths, second_paths = inspect(first), inspect(second)
    assert first_paths[0] != second_paths[0]
    assert subprocess.check_output(["systemctl", "--user", "show", "-p", "RuntimeMaxUSec", "--value",
                                    first_paths[0].name + ".service"], text=True).strip() == "35s"
    first.stdin.close()
    assert first.wait(timeout=5) == 17
    assert not any(path.exists() for path in first_paths)
    assert all(path.exists() for path in second_paths) and second.poll() is None
    second.terminate()
    assert second.wait(timeout=5) == 143
    assert not any(path.exists() for path in second_paths)
PY
    echo "Private displays, bus, arguments, exit status and detached worker cleanup across concurrent jobs passed."
    # Apps can only share GPU buffers through this Wayland global. The software
    # display lacks it, so check both.
    dmabuf=$(cat <<'PY'
import os, select, socket, struct
peer = socket.socket(socket.AF_UNIX)
peer.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ["WAYLAND_DISPLAY"]))
peer.sendall(struct.pack("=IHHI", 1, 1, 12, 2))  # wl_display.get_registry
found = b""
while select.select([peer], [], [], 1)[0]:
    found += peer.recv(65536)
print("gpu" if b"zwp_linux_dmabuf_v1" in found else "software")
PY
    )
    [[ $("$gui" -- python3 -IBS -c "$dmabuf") == software ]]
    card=
    for device in /dev/dri/renderD*; do
        [[ -r $device && -w $device ]] || continue
        card=$device
        [[ $("$gui" --gpu "$device" -- python3 -IBS -c "$dmabuf") == gpu ]]
    done
    if [[ $card ]]; then
        echo "GPU displays passed."
    else
        echo 'SKIP GPU displays (require access to a graphics card)'
    fi
    # Check all limits on the actual test service and hang on its private display.
    rc=0
    capture=()
    if [[ -x /usr/bin/grim ]]; then capture=(--screenshot-on-failure "$out/hung.png"); fi
    folder=$(LC_ALL=C "$gui" --seconds 2 "${capture[@]}" --high 256M --max 512M --swap 0 -- bash -ec '
        group=/sys/fs/cgroup$(cut -d: -f3 /proc/self/cgroup)
        [[ $(<"$group/memory.high") == 268435456 && $(<"$group/memory.max") == 536870912 ]]
        [[ $(<"$group/memory.swap.max") == 0 ]]
        echo "$HOME"
        exec sleep 12
    ' 2>"$out/summary") || rc=$?
    [[ $rc == 124 && -n $folder && ! -e $folder ]]
    grep -q "Memory peak:" "$out/summary"
    if [[ -x /usr/bin/grim ]]; then
        png "$out/hung.png" 1280 720
        "$gui" --screenshot "$out/check point.png" -- bash -ec '
            swaymsg "output * mode 640x480" >/dev/null
            XDG_RUNTIME_DIR=/invalid WAYLAND_DISPLAY=wrong "$DECK_GUI" --checkpoint
            swaymsg "output * mode 1280x720" >/dev/null'
        png "$out/check point.png" 640 480
        "$gui" --screenshot-on-failure "$out/ok.png" -- bash -ec '"$DECK_GUI" --checkpoint'
        [[ ! -e $out/ok.png ]]
        # A path created while the test is running must survive even on failure.
        rc=0
        "$gui" --screenshot "$out/race.png" -- bash -c 'echo keep >"$1"; exit 23' test "$out/race.png" 2>/dev/null || rc=$?
        [[ $rc == 23 && $(<"$out/race.png") == keep ]]
        rc=0
        "$gui" --screenshot "$out/lost.png" -- bash -c 'rm "$HOME/../display.json"' 2>/dev/null || rc=$?
        [[ $rc == 3 && ! -e $out/lost.png ]]
        echo "Private checkpoints, failure screenshots, exit status and output preservation passed."
    else
        echo 'SKIP Wayland screenshots (requires grim)'
    fi
else
    echo 'SKIP disposable GUI (requires Sway and dbus-daemon)'
fi

if [[ -x /usr/bin/chromium || -x /usr/bin/google-chrome-stable || -x /usr/bin/google-chrome ]]; then
    "$gui" --high 512M --max 1G --swap 0 --screenshot "$out/browser.png" --browser
    png "$out/browser.png"
    # Make the assertion fail in a throwaway copy after the synthetic click.
    sed 's/!= "Passed"/!= "never"/' "$gui" >"$out/browser-failure.py"
    rc=0
    python3 -IBS "$out/browser-failure.py" --screenshot-on-failure "$out/click.png" --browser 2>/dev/null || rc=$?
    [[ $rc == 3 ]]
    png "$out/click.png"
else
    echo 'SKIP headless browser check (requires Chromium or Chrome)'
fi
