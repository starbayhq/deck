#!/usr/bin/env bash
# Exercise only stand-in copies under a temporary home.
set -euo pipefail
umask 077
cd "$(dirname -- "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/test home" XDG_STATE_HOME="$tmp/test home/state"
mkdir -p "$HOME/settings"
tool=./tools/copied-config.sh
target="$HOME/settings/example.conf"
state="$XDG_STATE_HOME/starbay-deck/copied-config"
printf 'sensitive before\n' > "$tmp/old"
printf 'sensitive after' > "$tmp/new"
args=(--old "$tmp/old" --new "$tmp/new" --target "$target")
preview() {
    local expected=$1 rc=0
    shift
    "$tool" --json "$@" >"$tmp/report" 2>"$tmp/log" || rc=$?
    [[ $rc == "$expected" ]]
    if grep -qF -e sensitive -e "$tmp" "$tmp/report" "$tmp/log"; then exit 1; fi
}
check() { jq -se "length==1 and (.[0]|($1))" "$tmp/report" >/dev/null; }
plan() { jq -er 'select(.ready and .status=="pending" and (.verified|not)) | .plan_id | select(test("^[0-9a-f]{64}$"))' "$tmp/report"; }

preview 2 "${args[@]}" --apply
preview 2 --target "$target"
preview 3 "${args[@]}"
check '.status=="preserved" and .reason=="missing" and .plan_id==null'
[[ ! -e $target && ! -e $XDG_STATE_HOME ]]
ln -s missing "$target"
preview 3 "${args[@]}"
check '.reason=="linked"'
[[ $(readlink "$target") == missing ]]
unlink "$target"
cp "$tmp/old" "$target"
chmod 640 "$target"
ln "$target" "$tmp/extra"
preview 3 "${args[@]}"
check '.reason=="linked"'
unlink "$tmp/extra"
ln -s settings "$HOME/redirect"
preview 3 --old "$tmp/old" --new "$tmp/new" --target "$HOME/redirect/example.conf"
check '.reason=="linked"'
preview 3 --old "$tmp/missing" --new "$tmp/new" --target "$target"
check '.reason=="unknown"'
preview 3 --old "$target" --new "$tmp/new" --target "$target"
check '.status=="blocked"'
preview 3 --old "$tmp/old" --new "$tmp/new" --target "$tmp/outside"
check '.reason=="scope"'
preview 3 --old "$tmp/old" --new "$tmp/new" --target "$HOME/../outside"
[[ ! -e $tmp/outside && ! -e $XDG_STATE_HOME ]]
preview 3 --old "$tmp/old" --new "$tmp/new" --target "$HOME/redirect/../settings/example.conf"
check '.reason=="linked"'
ln -s "$tmp/old" "$tmp/link"
preview 3 --old "$tmp/link" --new "$tmp/new" --target "$target"
check '.reason=="linked"'

# A manually installed version stays unclaimed. Local changes and deletions stay put.
cp "$tmp/new" "$target"
preview 0 "${args[@]}"
check '.status=="current" and .verified and .plan_id==null'
preview 3 "${args[@]}" --undo
check '.status=="preserved" and .reason=="unknown"'
echo custom > "$target"
preview 3 "${args[@]}"
check '.reason=="edited"'
[[ $(<"$target") == custom ]]
cp "$tmp/old" "$target"
preview 0 "${args[@]}"
id=$(plan)
[[ ! -e $XDG_STATE_HOME ]]
echo changed >> "$tmp/new"
preview 4 "${args[@]}" --apply --expect-plan "$id"
check '.status=="stale"'
cmp "$tmp/old" "$target"
preview 0 "${args[@]}"
id=$(plan)
chmod 600 "$target"
preview 4 "${args[@]}" --apply --expect-plan "$id"
chmod 640 "$target"
ln -s "$tmp" "$XDG_STATE_HOME"
preview 3 "${args[@]}"
check '.reason=="linked"'
unlink "$XDG_STATE_HOME"

preview 0 "${args[@]}"
id=$(plan)
preview 0 "${args[@]}" --apply --expect-plan "$id"
check '.verified and .reason=="updated"'
cmp "$tmp/new" "$target"
[[ $(stat -c %a "$target") == 640 && $(stat -c %a "$state") == 700 ]]
records=("$state"/*)
[[ ${#records[@]} == 1 && $(stat -c %a "${records[0]}") == 600 ]]
preview 4 "${args[@]}" --apply --expect-plan "$id"
preview 0 "${args[@]}" --undo
check '.reason=="recorded" and .undo'
preview 4 "${args[@]}" --undo --expect-plan "$id" --apply
chmod 644 "$target"
preview 3 "${args[@]}" --undo
check '.reason=="edited"'
chmod 640 "$target"
chmod 640 "${records[0]}"
preview 3 "${args[@]}" --undo
check '.reason=="edited"'
chmod 600 "${records[0]}"
chmod 755 "$state"
preview 3 "${args[@]}" --undo
check '.reason=="state"'
chmod 700 "$state"
# A replaced template, corrupt recovery record, or later local edit blocks rollback.
mv "$tmp/new" "$tmp/original"
echo other > "$tmp/new"
preview 3 "${args[@]}" --undo
mv -T "$tmp/original" "$tmp/new"
cp "${records[0]}" "$tmp/pristine"
echo changed >> "${records[0]}"
preview 3 "${args[@]}" --undo
check '.reason=="edited"'
cp "$tmp/pristine" "${records[0]}"
cmp "$tmp/new" "$target"
# The backup can restore the copy without access to either template.
rm "$tmp/new"
preview 0 --target "$target" --undo
undo=$(plan)
preview 0 --target "$target" --undo --apply --expect-plan "$undo"
check '.verified and .reason=="restored"'
cmp "$tmp/old" "$target"
[[ $(stat -c %a "$target") == 640 && ! -e ${records[0]} ]]
preview 3 --target "$target" --undo

echo another > "$tmp/new"
preview 0 "${args[@]}"
preview 0 "${args[@]}" --apply --expect-plan "$(plan)"
preview 0 "${args[@]}" --undo
undo=$(plan)
echo custom >> "$target"
preview 4 "${args[@]}" --undo --apply --expect-plan "$undo"
preview 3 "${args[@]}" --undo
check '.reason=="edited"'
grep -qx custom "$target"

# Never claim a replacement, even if the owner copied the same bytes back.
cp "$tmp/new" "$tmp/replacement"
mv -T "$tmp/replacement" "$target"
preview 3 "${args[@]}" --undo
check '.reason=="unknown"'
cmp "$target" "$tmp/new"

# Older records must stay untouched when a later version arrives.
cp "$tmp/new" "$tmp/old"
echo later > "$tmp/new"
preview 0 "${args[@]}"
preview 0 "${args[@]}" --apply --expect-plan "$(plan)"
records=("$state"/*)
[[ ${#records[@]} == 2 ]]
preview 0 "${args[@]}" --undo
preview 0 "${args[@]}" --undo --apply --expect-plan "$(plan)"
cmp "$target" "$tmp/old"
preview 3 "${args[@]}" --undo
echo 'Copied settings, private backup, stale plans and reviewed recovery passed.'
