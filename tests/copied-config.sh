#!/usr/bin/env bash
# Exercise only stand-in copies under a temporary home.
set -euo pipefail
umask 077
cd "$(dirname -- "$0")/.."
source tests/tool.bash
export HOME="$tmp/test home" XDG_STATE_HOME="$tmp/test home/state"
mkdir -p "$HOME/settings"
tool=./tools/copied-config.sh
target="$HOME/settings/example.conf"
state="$XDG_STATE_HOME/starbay-deck/copied-config"
printf 'sensitive before\n' > "$tmp/old"
printf 'sensitive after' > "$tmp/new"
args=(--old "$tmp/old" --new "$tmp/new" --target "$target")
reject=(-e sensitive)
preview() { capture "$1" "$tool" --json "${@:2}"; }
check() { jq -se "length==1 and (.[0]|($1))" "$report" >/dev/null; }
refused() {
    local reason=$1
    shift
    preview 3 "$@"
    check ".reason==\"$reason\""
}
review() {
    preview 0 "$@"
    id=$(jq -er 'select(.ready and .status=="pending" and (.verified|not))
        | .plan_id | select(test("^[0-9a-f]{64}$"))' "$report")
}
apply_reviewed() {
    review "$@"
    preview 0 "$@" --apply --expect-plan "$id"
}

preview 2 "${args[@]}" --apply
preview 2 --target "$target"
preview 3 "${args[@]}"
check '.status=="preserved" and .reason=="missing" and .plan_id==null'
[[ ! -e $target && ! -e $XDG_STATE_HOME ]]
ln -s missing "$target"
refused linked "${args[@]}"
[[ $(readlink "$target") == missing ]]
unlink "$target"
cp "$tmp/old" "$target"
chmod 640 "$target"
ln "$target" "$tmp/extra"
refused linked "${args[@]}"
unlink "$tmp/extra"
ln -s settings "$HOME/redirect"
refused linked --old "$tmp/old" --new "$tmp/new" --target "$HOME/redirect/example.conf"
refused unknown --old "$tmp/missing" --new "$tmp/new" --target "$target"
preview 3 --old "$target" --new "$tmp/new" --target "$target"
check '.status=="blocked"'
refused scope --old "$tmp/old" --new "$tmp/new" --target "$tmp/outside"
preview 3 --old "$tmp/old" --new "$tmp/new" --target "$HOME/../outside"
[[ ! -e $tmp/outside && ! -e $XDG_STATE_HOME ]]
refused linked --old "$tmp/old" --new "$tmp/new" --target "$HOME/redirect/../settings/example.conf"
ln -s "$tmp/old" "$tmp/link"
refused linked --old "$tmp/link" --new "$tmp/new" --target "$target"

# A manually installed version stays unclaimed. Local changes and deletions stay put.
cp "$tmp/new" "$target"
preview 0 "${args[@]}"
check '.status=="current" and .verified and .plan_id==null'
preview 3 "${args[@]}" --undo
check '.status=="preserved" and .reason=="unknown"'
echo custom > "$target"
refused edited "${args[@]}"
[[ $(<"$target") == custom ]]
cp "$tmp/old" "$target"
review "${args[@]}"
[[ ! -e $XDG_STATE_HOME ]]
echo changed >> "$tmp/new"
preview 4 "${args[@]}" --apply --expect-plan "$id"
check '.status=="stale"'
cmp "$tmp/old" "$target"
review "${args[@]}"
chmod 600 "$target"
preview 4 "${args[@]}" --apply --expect-plan "$id"
chmod 640 "$target"
ln -s "$tmp" "$XDG_STATE_HOME"
refused linked "${args[@]}"
unlink "$XDG_STATE_HOME"

apply_reviewed "${args[@]}"
check '.verified and .reason=="updated"'
cmp "$tmp/new" "$target"
[[ $(stat -c %a "$target") == 640 && $(stat -c %a "$state") == 700 ]]
records=("$state"/*)
[[ ${#records[@]} == 1 && $(stat -c %a "${records[0]}") == 600 ]]
preview 4 "${args[@]}" --apply --expect-plan "$id"
preview 0 "${args[@]}" --undo
check '.reason=="recorded" and .undo'
preview 4 "${args[@]}" --undo --expect-plan "$id" --apply
changed_mode() {
    local before
    before=$(stat -c %a "$1")
    chmod "$2" "$1"
    refused "$3" "${args[@]}" --undo
    chmod "$before" "$1"
}
changed_mode "$target" 644 edited
changed_mode "${records[0]}" 640 edited
changed_mode "$state" 755 state
# A replaced template, corrupt recovery record, or later local edit blocks rollback.
mv "$tmp/new" "$tmp/original"
echo other > "$tmp/new"
preview 3 "${args[@]}" --undo
mv -T "$tmp/original" "$tmp/new"
cp "${records[0]}" "$tmp/pristine"
echo changed >> "${records[0]}"
refused edited "${args[@]}" --undo
cp "$tmp/pristine" "${records[0]}"
cmp "$tmp/new" "$target"
# The backup can restore the copy without access to either template.
rm "$tmp/new"
apply_reviewed --target "$target" --undo
check '.verified and .reason=="restored"'
cmp "$tmp/old" "$target"
[[ $(stat -c %a "$target") == 640 && ! -e ${records[0]} ]]
preview 3 --target "$target" --undo

echo another > "$tmp/new"
apply_reviewed "${args[@]}"
review "${args[@]}" --undo
echo custom >> "$target"
preview 4 "${args[@]}" --undo --apply --expect-plan "$id"
refused edited "${args[@]}" --undo
grep -qx custom "$target"

# Never claim a replacement, even if the owner copied the same bytes back.
cp "$tmp/new" "$tmp/replacement"
mv -T "$tmp/replacement" "$target"
refused unknown "${args[@]}" --undo
cmp "$target" "$tmp/new"

# Older records must stay untouched when a later version arrives.
cp "$tmp/new" "$tmp/old"
echo later > "$tmp/new"
apply_reviewed "${args[@]}"
records=("$state"/*)
[[ ${#records[@]} == 2 ]]
apply_reviewed "${args[@]}" --undo
cmp "$target" "$tmp/old"
preview 3 "${args[@]}" --undo
echo 'Copied settings, private backup, stale plans and reviewed recovery passed.'
