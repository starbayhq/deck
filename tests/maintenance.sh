#!/usr/bin/env bash
set -euo pipefail
cd -P "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME=$tmp XDG_STATE_HOME="$tmp/state"
log=./tools/maintenance.py
"$log" --json | jq -e '.history==[] and .pending=={}' >/dev/null
[[ ! -e $XDG_STATE_HOME ]]
if "$log" 'do/something' started 2>/dev/null; then exit 1; fi
"$log" theme started >/dev/null
if "$log" theme started 2>/dev/null; then exit 1; fi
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
echo '{}' >"$record"
if "$log" theme started 2>/dev/null; then exit 1; fi
[[ $(<"$record") == '{}' ]]
echo damaged >"$record"
if "$log" theme started 2>/dev/null; then exit 1; fi
[[ $(<"$record") == damaged ]]
mv "$record" "$tmp/keep"
ln -s "$tmp/keep" "$record"
if "$log" theme started 2>/dev/null; then exit 1; fi
[[ $(<"$tmp/keep") == damaged ]]
echo 'Maintenance outcomes, interrupted work and record preservation passed.'
