#!/usr/bin/env bash
# Use synthetic text in a temporary repository. Never display a matched line.
set -euo pipefail
cd -P "$(dirname "$0")/.."
checker="$PWD/tools/private-check.sh"
if [[ -e .git ]]; then "$checker" .; fi
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
unset PRIVATE_TERMS GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
repo="$tmp/project files"
git init -q "$repo"
cd "$repo"

check() {
    local status=0 expected=$1
    shift
    "$checker" "$@" >"$tmp/out" 2>"$tmp/error" || status=$?
    [[ $status == "$expected" ]]
    if grep -qiF -e "$tmp" -e sentinel -e 'PRIVATE KEY' "$tmp/out" "$tmp/error"; then exit 1; fi
    if [[ $expected == 0 ]]; then [[ ! -s $tmp/out && ! -s $tmp/error ]]; fi
}
check 2
check 2 --bad .
check 2 "$tmp"
check 0 .
mkdir folder
check 2 folder
ln -s "$repo" "$tmp/alias"
check 2 "$tmp/alias"
# Untracked files and binary assets stay out. A local Git setting can't
# run a project command during a scan.
printf '#!/bin/sh\ntouch "%s/unexpected"\n' "$tmp" >"$tmp/monitor"
chmod +x "$tmp/monitor"
printf '%s\n' 'safe' 'http://127.0.0.1' 'https://login.tailscale.com' >"folder/a file"
printf '\0sentinel' >asset
printf sentinel >untracked
ln -s ../elsewhere link
git add 'folder/a file' asset link
git config core.fsmonitor "$tmp/monitor"
PRIVATE_TERMS=sentinel check 0 .
PRIVATE_TERMS=sentinel check 0 --staged .
[[ ! -e $tmp/unexpected ]]
git config --unset core.fsmonitor

# A staged finding survives an unstaged fix and vice versa.
{
    printf 'ordinary\n'
    printf '%s%s\n' '-----BEGIN OPENSSH ' 'PRIVATE KEY-----'
    printf 'ghp_%032d\n' 1
    printf '%s%s\n' 'sk-' 'sentinelsentinelsentinelsentinel'
    printf '%s%s\n' '/home/' 'sentinel/projects'
    printf '%s%s\n' 'https://sentinel.' 'ts.net'
    printf 'https://%s@localhost\n' 'user:sentinel'
    printf '%s%s\n' '10.' '2.3.4' '100.' '127.1.2' '192.' '168.42.1' '172.' '31.0.1'
} >'folder/a file'
check 1 .
seq -f 'folder/a file:%g' 2 11 >"$tmp/expected"
cmp "$tmp/expected" "$tmp/out"
check 0 --staged .
git add 'folder/a file'
printf 'other\nsentinel-abc\nseNTinel.*\n' >'folder/a file'
check 0 .
check 1 --staged .
cmp "$tmp/expected" "$tmp/out"
PRIVATE_TERMS=$'unrelated\nSentinel.*' check 1 .
[[ $(<"$tmp/out") == 'folder/a file:3' ]]

# An indexed link is scanned as a target string, never followed.
printf sentinel >"$tmp/elsewhere"
rm 'folder/a file'
PRIVATE_TERMS=sentinel check 0 .
ln -sfn '/home/'"sentinel" link
check 1 .
[[ $(<"$tmp/out") == 'link:1' ]]
git add link
rm link
check 1 --staged .
grep -Fxq 'link:1' "$tmp/out"
# A linked parent or a special file stops inspection.
mv folder "$tmp/parent"
ln -s "$tmp/parent" folder
check 2 .
unlink folder
mkdir folder
mkfifo 'folder/a file'
check 2 .
rm 'folder/a file'
touch sentinel
git add sentinel
PRIVATE_TERMS=sentinel check 1 .
[[ $(<"$tmp/out") == '[private path]:0' ]]
echo 'Tracked and staged privacy checks, redaction and link checks passed.'
