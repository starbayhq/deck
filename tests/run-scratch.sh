#!/usr/bin/env bash
set -euo pipefail
cd -P "$(dirname "$0")/.."
tool=./tools/run-scratch.py
preview=0
"$tool" --json >/dev/null || preview=$?
if (( preview == 3 )); then
    echo 'Skipped scratch integration. A suitable user-owned disk cache with 1 GiB free is required.'
    exit 0
fi
(( preview == 0 ))
root=$(mktemp -d -- "${XDG_CACHE_HOME:-$HOME/.cache}/deck-test.XXXXXXXX")
trap 'find "$root" -type d -exec chmod u+rwx {} +; rm -rf -- "$root"' EXIT
export HOME="$root/home" XDG_CACHE_HOME="$root/private cache"
mkdir -m700 "$HOME" "$HOME/.cache" "$XDG_CACHE_HOME"
touch "$root/keep"
expect() {
    local status=$1 rc=0
    shift
    "$tool" "$@" >"$root/out" 2>"$root/err" || rc=$?
    [[ $rc == "$status" ]]
}
expect 0 --json
jq -e '.ready and .min_gib == 1 and .available_bytes >= 1073741824' "$root/out" >/dev/null
if grep -q 'private cache' "$root/out"; then exit 1; fi
expect 2 --min-gib 0
expect 2 --json -- touch "$root/forbidden"
expect 2 --
expect 3 --min-gib 99999999 -- touch "$root/forbidden"
ln -s "$XDG_CACHE_HOME" "$root/link"
for bad in "$root/link" "$root/missing" tmp "$root/../unsafe" /tmp; do
    XDG_CACHE_HOME=$bad expect 3 -- touch "$root/forbidden"
done
chmod 777 "$XDG_CACHE_HOME"
expect 3 -- touch "$root/forbidden"
chmod 700 "$XDG_CACHE_HOME"
[[ ! -e $root/forbidden && ! -e $root/missing && -z $(ls -A -- "$XDG_CACHE_HOME") ]]

expect 17 -- /bin/bash -c '
    set -eu
    [[ $TMPDIR == "$XDG_CACHE_HOME"/deck-scratch-* && $TMPDIR == "$TMP" && $TMP == "$TEMP" ]]
    [[ $(stat -c %a "$TMPDIR") == 700 && $1 == "with spaces" && $2 == "\${HOME}" && $3 == "" ]]
    touch "$TMPDIR/created"
    ln -s "$4" "$TMPDIR/other"
    exit 17
' job 'with spaces' "\${HOME}" '' "$root/keep"
[[ -f $root/keep && -z $(ls -A -- "$XDG_CACHE_HOME") ]]
# Read-only module caches must be removable without changing linked files or directories.
mkdir -m 750 "$root/other"
touch "$root/other/keep"
chmod 440 "$root/other/keep"
for status in 0 17; do
    expect "$status" -- /bin/bash -c '
        set -eu
        mkdir -p "$TMPDIR/mod/pkg"
        touch "$TMPDIR/mod/pkg/file"
        ln -s "$1" "$TMPDIR/mod/pkg/dir-link"
        ln "$1/keep" "$TMPDIR/mod/pkg/hard-link"
        chmod 555 "$TMPDIR/mod/pkg" "$TMPDIR/mod"
        exit "$2"
    ' job "$root/other" "$status"
    [[ -z $(ls -A -- "$XDG_CACHE_HOME") && ! -s $root/err ]]
    [[ $(stat -c %a "$root/other") == 750 && $(stat -c %a "$root/other/keep") == 440 ]]
done
XDG_CACHE_HOME='' expect 0 -- /bin/bash -c '[[ $TMPDIR == "$HOME"/.cache/deck-scratch-* ]]'
expect 3 -- ./does-not-exist
# Have the job interrupt its own wrapper. A stuck signal handler cannot leave a long-running job.
expect 143 -- /bin/bash -c 'kill -TERM "$PPID"; exec sleep 5'
[[ -z $(ls -A -- "$XDG_CACHE_HOME") ]]
expect 3 -- /bin/bash -c 'mv "$TMPDIR" "$HOME/moved"; mkdir "$TMPDIR"; touch "$TMPDIR/keep"; exit 19'
grep -Fq 'Job exited with status 19' "$root/err"
[[ -f $(find "$XDG_CACHE_HOME" -name keep -print -quit) && -d $HOME/moved ]]
echo 'Disk scratch preview, refusal, literal arguments, interruption and cleanup passed.'
