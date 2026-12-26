#!/usr/bin/env bash
# Keep every fixture self-expiring and under a temporary state root.
set -euo pipefail
cd -P "$(dirname -- "$0")/.."
jobs=$PWD/tools/jobs.py
if (( EUID == 0 )); then
    echo 'SKIP background jobs (requires an ordinary user)'
    exit 0
fi
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export XDG_STATE_HOME="$tmp/private state" HOME="$tmp/home" PATH="$tmp/bin:/usr/bin"
mkdir "$HOME" "$tmp/bin" "$tmp/working folder"
cd "$tmp/working folder"
root="$XDG_STATE_HOME/starbay-deck/jobs"
budget=(--high 128M --max 256M --swap 0)
run() {
    local expected=$1 rc=0
    shift
    "$jobs" --json "$@" >"$tmp/out" 2>"$tmp/err" || rc=$?
    [[ $rc == "$expected" ]]
    if grep -F -e "$tmp" -e sentinel "$tmp/out" "$tmp/err"; then exit 1; fi
}
check() { jq -e "$1" "$tmp/out" >/dev/null; }
run 0 list
check '.jobs==[]'
run 0 preview "${budget[@]}" --seconds 5 -- touch "$tmp/sentinel"
check '.status=="preview" and .inherit_slice and .same_dir and .inherit_path and .limits.seconds==5'
# A budget larger than the host must never reach systemd, even when the
# session cannot identify a user slice. The arithmetic is in run-limited.sh.
rc=0
"$jobs" start --capacity --high 999998G --max 999999G --swap 0 --seconds 1 --json -- touch "$tmp/sentinel" >"$tmp/out" || rc=$?
[[ $rc == 1 || $rc == 3 ]]
check '.status=="blocked" and (.capacity.status|IN("review","unavailable"))'
[[ ! -e $tmp/sentinel && ! -e $XDG_STATE_HOME ]]
for bad in 0 1.5 -1 86401; do
    run 2 start "${budget[@]}" --seconds "$bad" -- true
done
run 2 start --high 1G --max 1024M --swap 0 --seconds 5 -- true
run 2 start "${budget[@]}" --seconds 5
run 2 stop '../test'
run 2 status deck-job-123.service
run 2 verify ffffffffffffffff --port 65536
run 2 list -- true
run 3 stop ffffffffffffffff
ln -s "$tmp/home" "$tmp/link"
XDG_STATE_HOME="$tmp/link" run 3 start "${budget[@]}" --seconds 5 -- true
[[ ! -e $HOME/starbay-deck ]]
DBUS_SESSION_BUS_ADDRESS=unix:path=/dev/null/no-bus XDG_RUNTIME_DIR=/dev/null \
    run 3 start "${budget[@]}" --seconds 5 -- touch "$tmp/sentinel"
[[ ! -e $tmp/sentinel && -z $(ls -A "$root") ]]
if ! systemctl --user show -p Version --value >/dev/null 2>&1; then
    echo 'SKIP live background jobs (requires a systemd user manager)'
    exit 0
fi

# A child in its own POSIX session must also disappear when the unit stops.
cat >"$tmp/bin/sentinel-task" <<'PY'
#!/usr/bin/python3 -IBS
import os, subprocess, sys, time
assert sys.argv[1:] == ["with spaces", "${HOME}", ""]
assert "SENTINEL" not in os.environ and "DISPLAY" not in os.environ
print(os.getcwd(), os.environ["PATH"], sep="\n")
child = subprocess.Popen(["sleep", "20"], start_new_session=True)
print(child.pid, flush=True)
time.sleep(20)
PY
chmod +x "$tmp/bin/sentinel-task"
SENTINEL=private DISPLAY=:999 run 0 start "${budget[@]}" --seconds 15 -- sentinel-task "with spaces" "\${HOME}" ""
check '.status=="running" and .limits.MemoryHigh=="128M" and .usage.MemoryCurrent>0 and .usage.TasksCurrent>=1'
one=$(jq -r .id "$tmp/out")
dir="$root/$one"
for _ in {1..40}; do
    if [[ $(wc -l <"$dir/output.log") == 3 ]]; then break; fi
    sleep .05
done
printf '%s\n' "$PWD" "$PATH" | cmp - <(head -2 "$dir/output.log")
child=$(tail -1 "$dir/output.log")
[[ $child =~ ^[0-9]+$ && -e /proc/$child && ! -e $dir/request ]]
[[ $(stat -c %a "$dir") == 700 && $(stat -c %a "$dir/state" "$dir/output.log") == $'600\n600' ]]
if grep -F sentinel "$dir/state"; then exit 1; fi
unit="deck-job-$one.service"
[[ $(systemctl --user show "$unit" -p MemoryHigh --value) == 134217728 ]]
[[ $(systemctl --user show "$unit" -p MemoryMax --value) == 268435456 ]]
[[ $(systemctl --user show "$unit" -p MemorySwapMax --value) == 0 ]]
if systemctl --user show "$unit" -p ExecStart | grep -F sentinel; then exit 1; fi
if grep -q "/user@$(id -u).service/" /proc/self/cgroup; then
    [[ $(dirname "$(cut -d: -f3 /proc/self/cgroup)") == "$(dirname "$(cut -d: -f3 "/proc/$child/cgroup")")" ]]
fi
run 0 start "${budget[@]}" --seconds 15 -- python3 -IBS -c '
from http.server import HTTPServer, SimpleHTTPRequestHandler
server = HTTPServer(("127.0.0.1", 0), SimpleHTTPRequestHandler)
print(server.server_port, flush=True)
server.serve_forever()'
two=$(jq -r .id "$tmp/out")
log="$root/$two/output.log"
for _ in {1..40}; do [[ -s $log ]] && break; sleep .05; done
read -r port <"$log"
run 1 verify "$one" --port "$port"
check '.ready==false and .http=="no-owned-listener"'
[[ $(wc -l <"$log") == 1 ]]
run 0 verify "$two" --port "$port"
check '.ready and .http=="200"'
run 1 verify "$two"
run 0 list
check '.jobs | length==2 and all(.status=="running")'
cp "$dir/state" "$tmp/original"
jq '.invocation="00000000000000000000000000000000"' "$tmp/original" >"$dir/state"
run 3 stop "$one"
check '.status=="unverified"'
[[ -e /proc/$child ]]
cp "$tmp/original" "$dir/state"
run 0 stop "$one"
check '.status=="stopped"'
[[ ! -e /proc/$child ]]
run 0 status "$two"
check '.status=="running"'
run 0 stop "$two"
run 0 stop "$two"
check '.status=="stopped"'
run 0 start "${budget[@]}" --seconds 1 -- sleep 20
expire=$(jq -r .id "$tmp/out")
run 0 start "${budget[@]}" --seconds 5 -- sh -c 'echo done; exit 17'
finish=$(jq -r .id "$tmp/out")
run 0 start "${budget[@]}" --seconds 5 -- true
success=$(jq -r .id "$tmp/out")
sleep 1.5
run 0 status "$expire"
check '.status=="expired"'
run 0 status "$finish"
check '.status=="finished" and .exit_code==17'
run 1 verify "$finish"
run 0 verify "$success"
check '.ready and .exit_code==0'
run 3 start "${budget[@]}" --seconds 5 -- "$tmp/missing"
check '.status=="failed"'
echo 'Background job preview, private logs, limits, working directory, expiry, invocation and cleanup checks passed.'
