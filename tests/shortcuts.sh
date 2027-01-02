#!/usr/bin/env bash
# Exercise the live checker against recorded shapes, with real XKB layouts.
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v xkbcli >/dev/null; then
    echo "SKIP shortcut checks (xkbcli unavailable)"
    exit 0
fi

source tests/cli.bash
XKB=$(command -v xkbcli)
export XKB
cat >"$tmp/hyprctl" <<'SH'
#!/usr/bin/env bash
case "$*" in
    configerrors) echo "${ERRORS:-}" ;;
    '-j binds') if [[ -f $HOME/loaded ]]; then cat "$HOME/loaded"; else echo "$BINDS"; fi ;;
    reload)
        echo reload >>"$HOME/reloads"
        if [[ -f $HOME/stuck ]]; then echo 'no reply'; exit 73; fi
        echo ok
        if grep -Eq '"SUPER [+] CTRL [+] UP"' "$HOME/.config/hypr/bindings.lua"; then
            echo "$ACTIVE" >"$HOME/loaded"
        else
            rm -f "$HOME/loaded"
        fi ;;
    *) exit 1 ;;
esac
SH
cat >"$tmp/xkbcli" <<'SH'
#!/usr/bin/env bash
if [[ $1 == dump-keymap-wayland ]]; then
    exec "$XKB" compile-keymap --layout us --variant ""
fi
if [[ ${NO_ARROWS:-} == 1 && ${!#} == Up ]]; then cat >/dev/null; exit 0; fi
exec "$XKB" "$@"
SH
chmod +x "$tmp"/{hyprctl,xkbcli}
export PATH="$tmp:$PATH"
export BINDS='[{"key":"UP","keycode":0,"modmask":64},{"key":"","keycode":20,"modmask":68}]'

check() {
    local rc=0
    ./config/hypr/check.sh --json >"$tmp/result" 2>"$tmp/log" || rc=$?
    if [[ $rc != "$1" ]]; then
        cat "$tmp/log" "$tmp/result" >&2
        echo "Expected exit $1, got $rc" >&2
        exit 1
    fi
    if [[ $rc == 2 ]]; then
        [[ ! -s $tmp/result && -s $tmp/log ]]
    else
        jq -e "$2" "$tmp/result" >/dev/null
    fi
}

check 0 'all(.[]; .status == "available")'
BINDS='[{"key":"Super + Ctrl + down","keycode":0,"modmask":68}]' \
    check 1 '.volume.occupied == ["DOWN"]'
BINDS='[{"key":"code:111","keycode":0,"modmask":68},{"key":"","keycode":116,"modmask":68}]' \
    check 1 '.volume.occupied == ["UP","DOWN"]'
BINDS='[{"key":"DOWN","keycode":0,"modmask":68,"submap":"custom"}]' check 1 '.volume.occupied == ["DOWN"]'
BINDS='[{"key":"UP","keycode":0,"modmask":0,"ignore_mods":true}]' check 1 '.volume.occupied == ["UP"]'
BINDS='[{"key":"","keycode":0,"modmask":68,"catch_all":true}]' check 1 'all(.[]; .status == "conflict")'
BINDS='[]' check 2
BINDS='[{}]' check 2
ERRORS='Lua error' check 2
echo "Shortcut conflicts, physical keycodes and inspection failures passed."

volume='[{"key":"UP","description":"Volume up","repeat":true},{"key":"DOWN","description":"Volume down","repeat":true}]'
export ACTIVE
ACTIVE=$(jq -c 'map(. + {modmask:68,keycode:0,submap:"",submap_universal:true})' <<<"$volume")
# A binding limited to the default submap fails verification but still blocks undo.
(
    source lib/shortcuts.sh
    choices=volume
    BINDS=$(jq -c '.[0].submap_universal="true"' <<<"$ACTIVE")
    operation=check keys_active
    BINDS=$(jq -c 'map(.submap_universal=false)' <<<"$ACTIVE")
    if operation=check keys_active || operation=uninstall keys_active; then exit 1; fi
)

# Exercise the real installer without talking to a user session.

dir=$HOME/.config/hypr
keys=$dir/bindings.lua
mkdir -p "$dir" "$tmp/flight-kit"
echo '-- private sentinel' >"$tmp/flight-kit/bindings.lua"
ln -s "$tmp/flight-kit/bindings.lua" "$keys"
install=(./install.sh --only volume)
preview "${install[@]}"
assert_report 'any(.actions[]; .key=="keys" and .status=="preserved")'
if grep -Eq 'private sentinel|/flight-kit/' "$tmp/result"; then exit 1; fi
echo '-- personal edit' >>"$tmp/flight-kit/bindings.lua"
run 4 "${install[@]}" --yes --expect-plan "$id"
apply "${install[@]}"
assert_report '(.applied|not) and .changes==[]'
[[ ! -e $HOME/reloads && ! -e $HOME/.local/state/starbay-deck && -L $keys ]]
mv "$tmp/flight-kit/bindings.lua" "$tmp/flight-kit/moved"
run 3 ./install.sh --only volume --dry-run
unlink "$keys"
mv "$tmp/flight-kit/moved" "$tmp/flight-kit/bindings.lua"
rmdir "$dir"
ln -s "$tmp/flight-kit" "$dir"
# Stow links a whole folder by default. That is the same choice.
preview "${install[@]}"
assert_report 'any(.actions[]; .key=="keys" and .status=="preserved")'
if grep -Eq 'private sentinel|/flight-kit/' "$tmp/result"; then exit 1; fi
echo '-- another edit' >>"$tmp/flight-kit/bindings.lua"
run 4 "${install[@]}" --yes --expect-plan "$id"
mv "$tmp/flight-kit/bindings.lua" "$tmp/flight-kit/moved"
run 3 ./install.sh --only volume --dry-run
[[ ! -e $HOME/reloads && $(ls "$tmp/flight-kit") == moved ]]
mv "$tmp/flight-kit/moved" "$tmp/flight-kit/bindings.lua"
unlink "$dir"
echo "Personal bindings and stale approval checks passed."

export STOCK=/usr/share/omarchy/config/hypr/bindings.lua
if [[ ! -f $STOCK ]]; then
    echo "SKIP shortcut restoration (Omarchy bindings unavailable)"
    exit 0
fi
mkdir "$dir"
cp "$STOCK" "$keys"
NO_ARROWS=1 run 3 ./install.sh --only volume --dry-run
assert_report 'any(.actions[]; .key=="keys" and .status=="waiting" and (.effect | contains("workstation keyboard")))'
grep -q 'arrow keys' "$tmp/log"
cmp "$STOCK" "$keys"
mkdir "$tmp/kit"
: >"$tmp/kit/packages.list"
BINDS='[{"key":"UP","keycode":0,"modmask":68}]' run 3 ./install.sh --flight-kit "$tmp/kit" --dry-run
assert_report 'any(.actions[]; .key=="keys" and .status=="conflict" and (.effect | contains("--skip-volume")))'
preview ./install.sh --flight-kit "$tmp/kit" --skip-volume
./install.sh --flight-kit "$tmp/kit" --dry-run >"$tmp/screen"
grep -Fq -- '--skip-volume' "$tmp/screen"
sed -n '/Pending changes/,$p' "$tmp/screen" | grep -F 'Super+Ctrl+↑/↓' | grep -Fq 'reload Hyprland'
if grep -E -- '--keep-|linked settings|No packages listed' "$tmp/screen"; then exit 1; fi
[[ ! -e $HOME/reloads ]]
apply "${install[@]}"
assert_report '.applied and [.changes[].key]==["keys"]'
if grep -Fxq ok "$tmp/log"; then exit 1; fi
# Without a reload the old shortcuts still run. Undo again to finish.
preview ./uninstall.sh
touch "$HOME/stuck"
run 3 ./uninstall.sh --yes --expect-plan "$id"
assert_report '.message | contains("no reply")'
rm "$HOME/stuck"
cmp "$STOCK" "$keys"
[[ -f $HOME/loaded ]]
apply ./uninstall.sh
assert_report '.applied and [.changes[].key]==["keys"]'
cmp "$STOCK" "$keys"
[[ ! -f $HOME/loaded ]]
preview ./uninstall.sh
assert_report '.actions==[]'

# The docs suggest adding a shortcut of your own to the same file.
line='o.bind("SUPER + CTRL + Y", "Next wallpaper", "omarchy theme bg next")'
apply ./install.sh --flight-kit "$tmp/kit"
# Finish a record that an interruption left open before you edit the file.
rm "$HOME/.local/state/starbay-flight-kit/keys/done"
run 1 ./check.sh --flight-kit "$tmp/kit"
apply ./install.sh --flight-kit "$tmp/kit"
assert_report '[.changes[].key]==["keys"]'
echo "$line" >>"$keys"
run 0 ./check.sh --flight-kit "$tmp/kit"
assert_report 'any(.actions[]; .key=="keys" and .status=="present")'
apply ./uninstall.sh --flight-kit "$tmp/kit"
{ cat "$STOCK"; echo "$line"; } | cmp - "$keys"
[[ $(tail -n1 "$HOME/reloads") == reload && ! -e $HOME/.local/state/starbay-flight-kit/flight-kit ]]
run 3 ./install.sh --flight-kit "$tmp/kit" --dry-run
assert_report 'any(.actions[]; .key=="keys" and .status=="conflict" and (.effect|contains("--skip-volume")))'
cp "$STOCK" "$keys"
# A missing file is not a custom one.
apply ./install.sh --flight-kit "$tmp/kit"
rm "$keys"
run 3 ./install.sh --flight-kit "$tmp/kit" --dry-run
assert_report 'any(.actions[]; .key=="keys" and .status=="conflict" and (.effect|contains("missing")) and (.effect|contains("undo")))'
apply ./uninstall.sh --flight-kit "$tmp/kit"
cmp "$STOCK" "$keys"
# The first preview kept no copy of the lines. Edits above them must not hide them.
apply ./install.sh --flight-kit "$tmp/kit"
rm "$HOME/.local/state/starbay-flight-kit/keys/added"
for edit in 1,20d '/SUPER + CTRL + \(UP\|DOWN\)"/d'; do
    sed -i "$edit" "$keys"
    run 0 ./check.sh --flight-kit "$tmp/kit"
    assert_report 'any(.actions[]; .key=="keys" and .status=="preserved")'
done
mv "$keys" "$tmp/aside"
apply ./uninstall.sh --flight-kit "$tmp/kit"
cmp "$STOCK" "$keys"
# The same chord and name can do something else now.
apply ./install.sh --flight-kit "$tmp/kit"
sed -i 's/audio = "raise"/audio = "lower"/' "$keys"
hyprctl reload >/dev/null
run 0 ./check.sh --flight-kit "$tmp/kit"
assert_report 'any(.actions[]; .key=="keys" and .status=="preserved")'
cp "$STOCK" "$keys"
apply ./uninstall.sh --flight-kit "$tmp/kit"
# A changed Deck shortcut belongs to its owner. Another package still installs.
apply ./install.sh --flight-kit "$tmp/kit"
sed -i 's/"Volume up"/"Louder"/' "$keys"
ACTIVE=$(jq -c 'map(if .key=="UP" then .description="Louder" else . end)' <<<"$ACTIVE") hyprctl reload >/dev/null
run 0 ./check.sh --flight-kit "$tmp/kit"
assert_report 'any(.actions[]; .key=="keys" and .status=="preserved")'
apply ./uninstall.sh --flight-kit "$tmp/kit"
assert_report 'any(.actions[]; .key=="keys" and .status=="preserved" and (.effect|contains("take out Deck")))'
# Their own volume key may share the chord and the name.
{ cat "$STOCK"; grep '^--' config/hypr/volume.lua
  echo 'o.bind("SUPER + CTRL + UP", "Volume up", "mine", { repeating = true })'; } >"$keys"
cp "$keys" "$tmp/mine"
hyprctl reload >/dev/null
apply ./uninstall.sh --flight-kit "$tmp/kit"
cmp "$tmp/mine" "$keys"
[[ ! -e $HOME/.local/state/starbay-flight-kit/flight-kit ]]
cp "$STOCK" "$keys"
hyprctl reload >/dev/null
echo "Later shortcuts, removal of Deck's own lines and changed shortcuts passed."

# A later Stow link takes ownership. Undo leaves the link and session alone.
apply "${install[@]}"
mv "$keys" "$tmp/previous"
ln -s "$tmp/flight-kit/bindings.lua" "$keys"
cp "$HOME/reloads" "$tmp/before"
run 0 ./check.sh
assert_report 'any(.actions[]; .key=="keys" and .status=="preserved")'
apply ./uninstall.sh
assert_report '(.applied|not) and any(.actions[]; .key=="keys" and .status=="preserved")'
[[ -L $keys && $keys -ef $tmp/flight-kit/bindings.lua ]]
cmp "$tmp/before" "$HOME/reloads"
echo "Shortcut undo and personal links passed in both setup orders."
