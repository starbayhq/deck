#!/usr/bin/env bash
set -euo pipefail
cd -P "$(dirname "$0")/.."
source tests/tool.bash
log=./tools/maintenance.py
"$log" --json | jq -e '.history==[] and .pending=={}' >/dev/null
[[ ! -e $XDG_STATE_HOME ]]
capture 2 "$log" 'do/something' started
"$log" theme started >/dev/null
capture 1 "$log" theme started
"$log" --json | jq -e '.pending.theme=="started" and (.history|length)==1' >/dev/null
"$log" theme pending-reboot >/dev/null
"$log" editor kept >/dev/null
"$log" service skipped >/dev/null
"$log" config applied >/dev/null
"$log" config undone >/dev/null
"$log" --json | jq -e '.pending=={theme:"pending-reboot"} and (.history|length)==6 and
    all(.history[]; keys==["state","step","time"])' >/dev/null
"$log" theme verified --json | jq -e '.pending=={}' >/dev/null
record="$XDG_STATE_HOME/starbay-deck/doctor/maintenance.json"
[[ $(stat -c %a "$record") == 600 ]]
for invalid in '{}' damaged; do
    echo "$invalid" >"$record"
    capture 1 "$log" theme started
    [[ $(<"$record") == "$invalid" ]]
done
mv "$record" "$tmp/keep"
ln -s "$tmp/keep" "$record"
capture 1 "$log" theme started
[[ $(<"$tmp/keep") == damaged ]]
echo 'Maintenance outcomes, interrupted work and record preservation passed.'
