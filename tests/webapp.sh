#!/usr/bin/env bash
# Exercise private launchers without a running session, downloads or real URLs.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/my home"
name="Pilot's Notes"
url=https://private.invalid/secretplace
apps=$HOME/.local/share/applications
target=$apps/$name.desktop
icons=$HOME/.local/share/icons/hicolor/256x256/apps
mkdir "$HOME" "$tmp/bin"

cat >"$tmp/bin/omarchy" <<'SH'
#!/bin/bash
set -eu
tmp=${0%/bin/omarchy}
echo called >>"$tmp/calls"
[[ $# == 5 && $1 == webapp && $2 == install && $5 == user-home && $HOME != "$tmp/my home" ]]
if [[ -f $tmp/fail ]]; then echo "$4"; echo "$4" >&2; exit 1; fi
if [[ -f $tmp/race ]]; then echo personal >"$tmp/my home/.local/share/applications/$3.desktop"; fi
dir=$HOME/.local/share/applications
mkdir -p "$dir"
cat >"$dir/$3.desktop" <<EOF
[Desktop Entry]
Version=1.0
Name=$3
Exec=omarchy-launch-webapp "$4"
Terminal=false
Type=Application
Icon=$5
StartupNotify=true
StartupWMClass=chrome-private.invalid__secretplace-Default
EOF
chmod 700 "$dir/$3.desktop"
if [[ -f $tmp/bad-icon ]]; then sed -i 's/^Icon=.*/Icon=unexpected/' "$dir/$3.desktop"; fi
SH
chmod +x "$tmp/bin/omarchy"

run() {
    local expected=$1 status=$2 rc=0
    shift 2
    env -i HOME="$HOME" PATH="$tmp/bin:/usr/bin" XDG_DATA_DIRS="$tmp/system" ./tools/webapp.sh --json "$@" \
        >"$tmp/out" 2>"$tmp/log" || rc=$?
    if grep -Eq 'private\.invalid|secretplace|hiddenpass' "$tmp/out" "$tmp/log"; then
        echo "Private input appeared in output" >&2
        exit 1
    fi
    [[ $rc == "$expected" ]] || { cat "$tmp/out" "$tmp/log"; exit 1; }
    if [[ $rc != 2 ]]; then
        jq -se --arg status "$status" --arg target "$target" --argjson code "$rc" '
            length == 1 and (.[0] | .ready == ($code == 0) and .target == $target and
                (.effect | length > 0) and .status == $status)' "$tmp/out" >/dev/null
    fi
}

run 2 usage </dev/null
run 2 usage "$name" "$url" </dev/null
for bad in '' '../secretplace' $'Notes\nsecretplace' "$url"; do
    run 2 usage "$bad" </dev/null
done
run 0 pending "$name" </dev/null
run 0 absent --undo "$name" </dev/null
[[ -z $(find "$HOME" -mindepth 1 -print -quit) && ! -e $tmp/calls ]]
mkdir -p "$tmp/system/applications"
touch "$tmp/system/applications/$name.desktop"
run 3 conflict "$name" </dev/null
run 3 conflict --apply "$name" <<<"$url"
rm "$tmp/system/applications/$name.desktop"
for bad in '' 'file:///secretplace' 'https://user:hiddenpass@private.invalid' "$url more" \
    'https://private.invalid:99999/' "$url"$'\nmore'; do
    run 3 conflict --apply "$name" <<<"$bad"
done
printf '%s\0' "$url" | run 3 conflict --apply "$name"
[[ ! -e $tmp/calls && ! -e $target ]]
for problem in fail bad-icon; do
    touch "$tmp/$problem"
    run 3 failed --apply "$name" <<<"$url"
    [[ ! -e $target ]]
    rm "$tmp/$problem" "$tmp/calls"
done

mkdir -p "$icons"
echo personal >"$icons/pilot-s-notes.png"
run 0 added --apply "$name" <<<"$url"
grep -Fxq "Exec=omarchy-launch-webapp \"$url\"" "$target"
[[ $(stat -c %a "$target") == 700 && $(grep -rlF private.invalid "$HOME") == "$target" ]]
cp -p "$target" "$tmp/original"
run 0 present --apply "$name" <<<"$url"
run 0 pending --undo "$name" </dev/null
[[ $(<"$tmp/calls") == called ]]
cmp "$tmp/original" "$target"
echo '# personal' >>"$target"
run 3 conflict --undo --apply "$name" </dev/null
grep -Fxq '# personal' "$target"
cp -p "$tmp/original" "$target"
run 0 removed --undo --apply "$name" </dev/null
[[ ! -e $target && $(<"$icons/pilot-s-notes.png") == personal ]]
run 0 absent --undo --apply "$name" </dev/null

# A manually removed launcher leaves a record. Clear it only on explicit undo.
run 0 added --apply "$name" <<<"$url"
rm "$target"
run 3 conflict --apply "$name" <<<"$url"
run 0 pending --undo "$name" </dev/null
run 0 removed --undo --apply "$name" </dev/null
run 0 pending "$name" </dev/null

# A launcher created during staging stays personal, even on a later undo.
touch "$tmp/race"
run 3 conflict --apply "$name" <<<"$url"
rm "$tmp/race" "$tmp/calls"
run 0 preserved --apply "$name" <<<"$url"
run 0 preserved --undo --apply "$name" </dev/null
[[ $(<"$target") == personal ]]
mv "$target" "$tmp/personal"
ln -s "$tmp/missing" "$target"
run 3 conflict --apply "$name" <<<"$url"
[[ -L $target && ! -e $tmp/missing ]]
unlink "$target"
mv "$apps" "$tmp/linked"
ln -s "$tmp/linked" "$apps"
run 3 conflict --apply "$name" <<<"$url"
[[ ! -e $target && ! -e $tmp/calls ]]
echo "Private web apps, recovery, local edits and linked destinations passed."
