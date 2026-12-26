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
# Both the empty sky and the top half of each reflection use terminal paper.
if grep -Fq '30;40;43' "$tmp/art"; then exit 1; fi
grep -Fq $'\e[49m    \e[38;2;255;171;115;49m▄▄▄▄▄▄\e[49m' "$tmp/art"
sed -E $'s/\033\\[[0-9;]+m//g; s/^  //; s/ /./g' "$tmp/art" >"$tmp/cells"
diff -u "$tmp/cells" - <<'CELLS'
...▄▄▀▀▀▀▄▄...
..▀▀▀▀▀▀▀▀▀▀..
.▀▀▀▀▀▀▀▀▀▀▀▀.
▄▀▀▀▀▀▀▀▀▀▀▀▀▄
▀▀▀▀▀▀▀▀▀▀▀▀▀▀
....▄▄▄▄▄▄....
......▄▄......
CELLS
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
grep '[▀▄]' "$tmp/out" >"$tmp/display"
cmp "$tmp/art" "$tmp/display"
for flag in SSH_CONNECTION=remote NO_COLOR=1 TERM=dumb; do
    terminal "$flag"
    if grep -q '[▀▄]' "$tmp/out"; then exit 1; fi
done
bash --norc -c 'source "$HOME/.bashrc"; :' >"$tmp/out"
[[ ! -s $tmp/out ]]

# Keep later edits and exact original bytes, including a missing newline.
run 0 "$tool" --undo --apply
cmp "$tmp/original" "$rc"
run 0 "$tool" --apply
echo 'second=2' >>"$rc"
cp "$rc" "$tmp/enabled"

# The block written by 30deaf6, between two personal lines. Keep this
# fixture independent of the current renderer so upgrades stay testable.
cp "$tmp/original" "$tmp/legacy"
cat >>"$tmp/legacy" <<'BASH'

# Deck sunrise
if [[ $- == *i* && -t 0 && -t 1 && ${TERM:-dumb} != dumb &&
      -z ${NO_COLOR:-}${SSH_CONNECTION:-}${SSH_TTY:-}${BASH_EXECUTION_STRING:-}${DECK_SUNRISE_SHOWN:-} ]]; then
    export DECK_SUNRISE_SHOWN=1
    builtin printf '  \e[38;2;30;40;43;48;2;30;40;43m▀▀▀\e[38;2;30;40;43;48;2;255;241;216m▀▀\e[38;2;255;241;216;48;2;255;241;216m▀▀▀▀\e[38;2;30;40;43;48;2;255;241;216m▀▀\e[38;2;30;40;43;48;2;30;40;43m▀▀▀\e[0m
  \e[38;2;30;40;43;48;2;30;40;43m▀▀\e[38;2;255;218;152;48;2;255;218;152m▀▀▀▀▀▀▀▀▀▀\e[38;2;30;40;43;48;2;30;40;43m▀▀\e[0m
  \e[38;2;30;40;43;48;2;30;40;43m▀\e[38;2;255;171;115;48;2;255;171;115m▀▀▀▀▀▀▀▀▀▀▀▀\e[38;2;30;40;43;48;2;30;40;43m▀\e[0m
  \e[38;2;30;40;43;48;2;72;99;86m▀\e[38;2;251;148;142;48;2;72;99;86m▀\e[38;2;251;148;142;48;2;251;148;142m▀▀▀▀▀▀▀▀▀▀\e[38;2;251;148;142;48;2;72;99;86m▀\e[38;2;30;40;43;48;2;72;99;86m▀\e[0m
  \e[38;2;72;99;86;48;2;128;193;178m▀▀▀▀\e[38;2;251;148;142;48;2;128;193;178m▀▀▀▀▀▀\e[38;2;72;99;86;48;2;128;193;178m▀▀▀▀\e[0m
  \e[38;2;30;40;43;48;2;30;40;43m▀▀▀▀\e[38;2;30;40;43;48;2;255;171;115m▀▀▀▀▀▀\e[38;2;30;40;43;48;2;30;40;43m▀▀▀▀\e[0m
  \e[38;2;30;40;43;48;2;30;40;43m▀▀▀▀▀▀\e[38;2;30;40;43;48;2;255;171;115m▀▀\e[38;2;30;40;43;48;2;30;40;43m▀▀▀▀▀▀\e[0m\n'
fi
# End Deck sunrise
second=2
BASH
cat "$tmp/legacy" >"$rc"
run 0 "$tool"
assert_report '.status == "pending" and (.effect | contains("background"))'
cmp "$tmp/legacy" "$rc"
run 0 "$tool" --apply
assert_report '.status == "updated"'
cmp "$tmp/enabled" "$rc"
run 0 "$tool" --apply
assert_report '.status == "present"'
cmp "$tmp/enabled" "$rc"
run 0 "$tool" --undo
assert_report '.status == "pending"'
cmp "$tmp/enabled" "$rc"
run 0 "$tool" --undo --apply
assert_report '.status == "removed"'
printf '\nsecond=2\n' >>"$tmp/original"
cmp "$tmp/original" "$rc"
run 0 "$tool" --undo --apply
assert_report '.status == "absent"'

# The old greeting can also be removed directly. User edits and multiple
# greetings in the same file must prevent either change.
cat "$tmp/legacy" >"$rc"
run 0 "$tool" --undo --apply
assert_report '.status == "removed"'
cmp "$tmp/original" "$rc"
sed 's/30;40;43/1;2;3/' "$tmp/legacy" >"$tmp/custom"
cat "$tmp/legacy" "$tmp/enabled" >"$tmp/duplicate"
for input in "$tmp/custom" "$tmp/duplicate"; do
    cat "$input" >"$rc"
    run 3 "$tool" --apply
    assert_report '.status == "conflict"'
    run 3 "$tool" --undo --apply
    assert_report '.status == "conflict"'
    cmp "$input" "$rc"
done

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
echo "Sunrise background, local Bash startup, quiet sessions, upgrade and exact undo passed."
