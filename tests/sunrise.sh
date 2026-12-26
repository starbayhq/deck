#!/usr/bin/env bash
# Exercise opt-in, Bash startup and exact undo without a desktop or theme.
set -euo pipefail
cd "$(dirname "$0")/.."
source tests/cli.bash
tool=./tools/sunrise.sh
rc=$HOME/.bashrc
printf '%s\n' '[[ $- == *i* ]] || return' 'PS1=""' >"$rc"
printf '%s' 'first=1' >>"$rc"
chmod 640 "$rc"
cp "$rc" "$tmp/original"
unset NO_COLOR

"$tool" >"$tmp/preview"
head -7 "$tmp/preview" >"$tmp/art"
[[ $(grep -o '▀' "$tmp/art" | wc -l) == 98 ]]
run 0 "$tool"
assert_report '.ready and .status == "pending"'
cmp "$rc" "$tmp/original"
run 0 "$tool" --apply
assert_report '.status == "added"'
[[ $(stat -c %a "$rc") == 640 ]]
run 0 "$tool" --apply
assert_report '.status == "present"'

# Start real interactive Bash on a disposable pseudo-terminal. Nested Bash
# inherits the guard and neither redirected nor remote sessions should draw.
terminal() {
    printf 'bash -i\nexit\nexit\n' |
        env -i HOME="$HOME" PATH=/usr/bin SHELL=/bin/bash TERM=xterm-256color "$@" \
        script -qec 'bash -i' /dev/null | tr -d '\r' >"$tmp/out"
}
terminal
grep '▀' "$tmp/out" >"$tmp/display"
cmp "$tmp/art" "$tmp/display"
for flag in SSH_CONNECTION=remote NO_COLOR=1 TERM=dumb; do
    terminal "$flag"
    if grep -q '▀' "$tmp/out"; then exit 1; fi
done
bash --norc -c 'source "$HOME/.bashrc"; :' >"$tmp/out"
[[ ! -s $tmp/out ]]

# Keep later edits and exact original bytes, including a missing newline.
run 0 "$tool" --undo --apply
cmp "$tmp/original" "$rc"
run 0 "$tool" --apply
echo 'second=2' >>"$rc"
cp "$rc" "$tmp/enabled"
run 0 "$tool" --undo
assert_report '.status == "pending"'
cmp "$tmp/enabled" "$rc"
run 0 "$tool" --undo --apply
assert_report '.status == "removed"'
printf '\nsecond=2\n' >>"$tmp/original"
cmp "$tmp/original" "$rc"
run 0 "$tool" --undo --apply
assert_report '.status == "absent"'

echo 'touch "$HOME/unexpected"' >"$rc"
run 0 "$tool" --apply
run 0 "$tool" --undo --apply
[[ $(<"$rc") == 'touch "$HOME/unexpected"' ]]
echo 'if true' >>"$rc"
run 3 "$tool" --apply
assert_report '.status == "conflict"'
printf 'continued=1 \\\n' >"$rc"
run 3 "$tool" --apply
assert_report '.status == "conflict"'
sed 's/builtin printf/builtin  printf/' "$tmp/enabled" >"$rc"
cp "$rc" "$tmp/edited"
run 3 "$tool" --undo --apply
assert_report '.status == "conflict"'
cmp "$tmp/edited" "$rc"
mv "$rc" "$tmp/linked"
ln -s "$tmp/linked" "$rc"
run 3 "$tool" --apply
[[ -L $rc ]]
cmp "$tmp/linked" "$tmp/edited"
echo "Sunrise preview, local Bash startup, quiet sessions and exact undo passed."
