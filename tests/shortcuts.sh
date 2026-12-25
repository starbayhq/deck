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
        if grep -Eq '"SUPER [+] CTRL [+] (UP|J)"' "$HOME/.config/hypr/bindings.lua"; then
            echo "$ACTIVE" >"$HOME/loaded"
        else
            rm -f "$HOME/loaded"
        fi ;;
    *) exit 1 ;;
esac
SH
cat >"$tmp/omarchy" <<'SH'
#!/usr/bin/env bash
[[ $* == 'plugin list --json' ]] || exit 1
if [[ -f $HOME/.config/omarchy/shell.json ]]; then
    jq '[.plugins[] | {enabled:true} + .]' "$HOME/.config/omarchy/shell.json"
else
    echo "$PLUGINS"
fi
SH
printf '#!/bin/sh\n[ ! -f "$HOME/stuck" ]\n' >"$tmp/omarchy-shell"
chmod +x "$tmp/omarchy-shell"
cat >"$tmp/xkbcli" <<'SH'
#!/usr/bin/env bash
if [[ $1 == dump-keymap-wayland ]]; then
    exec "$XKB" compile-keymap --layout us --variant "${VARIANT:-}"
fi
if [[ ${NO_ARROWS:-} == 1 && ${!#} == Up ]]; then cat >/dev/null; exit 0; fi
exec "$XKB" "$@"
SH
chmod +x "$tmp"/{hyprctl,omarchy,xkbcli}
export PATH="$tmp:$PATH"
export BINDS='[{"key":"UP","keycode":0,"modmask":64},{"key":"","keycode":20,"modmask":68}]'
export PLUGINS='[{"id":"omarchy.audio","enabled":true}]'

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

check 0 '.volume.status == "available" and .jotdown.status == "skip"'
./config/hypr/check.sh --include-jotdown --json | jq -e '.jotdown.status == "available"' >/dev/null
PLUGINS='[{"id":"arpitjalan.jotdown","enabled":false}]' check 0 '.jotdown.status == "skip"'
PLUGINS='[{"id":"arpitjalan.jotdown","enabled":true}]'
check 0 'all(.[]; .status == "available")'
BINDS='[{"key":"Super + Ctrl + down","keycode":0,"modmask":68}]' \
    check 1 '.volume.occupied == ["DOWN"] and .jotdown.status == "available"'
BINDS='[{"key":"code:111","keycode":0,"modmask":68},{"key":"","keycode":116,"modmask":68}]' \
    check 1 '.volume.occupied == ["UP","DOWN"]'
BINDS='[{"key":"","keycode":44,"modmask":68}]' check 1 '.jotdown.occupied == ["J"]'
BINDS='[{"key":"DOWN","keycode":0,"modmask":68,"submap":"custom"}]' check 1 '.volume.occupied == ["DOWN"]'
VARIANT=dvorak BINDS='[{"key":"","keycode":54,"modmask":68}]' check 1 '.jotdown.status == "conflict"'
BINDS='[{"key":"J","keycode":0,"modmask":68,"description":"JotDown"}]' check 1 '.jotdown.status == "conflict"'
BINDS='[{"key":"UP","keycode":0,"modmask":0,"ignore_mods":true}]' check 1 '.volume.occupied == ["UP"]'
BINDS='[{"key":"","keycode":0,"modmask":68,"catch_all":true}]' check 1 'all(.[]; .status == "conflict")'
BINDS='[]' check 2
BINDS='[{}]' check 2
PLUGINS='[{}]' check 2
PLUGINS=invalid check 2
ERRORS='Lua error' check 2
echo "Shortcut conflicts, physical keycodes, plugin choices and inspection failures passed."

# Exercise the real installer without talking to a user session.

dir=$HOME/.config/hypr
keys=$dir/bindings.lua
mkdir -p "$dir" "$tmp/flight-kit"
echo '-- private sentinel' >"$tmp/flight-kit/bindings.lua"
ln -s "$tmp/flight-kit/bindings.lua" "$keys"
install=(./install.sh --only volume,jotdown)
preview "${install[@]}"
assert_report 'any(.actions[]; .key=="keys" and .status=="preserved") and
    any(.actions[]; .key=="jotdown" and .status=="present")'
if grep -Eq 'private sentinel|/flight-kit/' "$tmp/result"; then exit 1; fi
echo '-- personal edit' >>"$tmp/flight-kit/bindings.lua"
run 4 "${install[@]}" --yes --expect-plan "$id"
apply "${install[@]}"
assert_report '(.applied|not) and .changes==[]'
PLUGINS='[]' run 3 "${install[@]}" --dry-run
assert_report 'any(.actions[]; .key=="jotdown" and .status=="waiting")'
PLUGINS='[{"id":"arpitjalan.jotdown","enabled":false}]' run 3 "${install[@]}" --dry-run
assert_report 'any(.actions[]; .key=="jotdown" and .status=="conflict")'
PLUGINS='[{"id":"arpitjalan.jotdown","enabled":"yes"}]' run 2 "${install[@]}" --dry-run
PLUGINS=invalid run 0 ./check.sh --only volume
[[ ! -e $HOME/reloads && ! -e $HOME/.local/state/starbay-deck && -L $keys ]]
mv "$tmp/flight-kit/bindings.lua" "$tmp/flight-kit/moved"
run 3 ./install.sh --only volume --dry-run
unlink "$keys"
mv "$tmp/flight-kit/moved" "$tmp/flight-kit/bindings.lua"
rmdir "$dir"
ln -s "$tmp/flight-kit" "$dir"
run 3 ./install.sh --only volume --dry-run
unlink "$dir"
echo "Personal bindings, plugin ownership and stale approval checks passed."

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
[[ ! -e $HOME/reloads ]]
volume='[{"key":"UP","description":"Volume up","repeat":true},{"key":"DOWN","description":"Volume down","repeat":true}]'
notes='[{"key":"J","description":"JotDown","repeat":false}]'
export ACTIVE
ACTIVE=$(jq -cn --argjson v "$volume" --argjson j "$notes" \
    '($v+$j) | map(. + {modmask:68,keycode:0,submap:""})')
for part in volume jotdown; do
    # The other binding belongs to the user and must still work on undo.
    BINDS=$(jq -c --arg part "$part" 'map(select((.key=="J") == ($part=="volume")))' <<<"$ACTIVE")
    run 3 "${install[@]}" --dry-run
    apply ./install.sh --only "$part"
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
done

BINDS='[{"key":"K","keycode":0,"modmask":64}]'
# Start just after the archive was published. Exercise the real settings,
# verification and recovery paths without downloading a plugin.
(
    source lib/files.sh
    shell=$HOME/.config/omarchy/shell.json
    plugin=$HOME/${targets[jotdown]}
    record=$HOME/.local/state/starbay-deck/jotdown
    mkdir -p "$record" "$plugin"
    echo absent > "$record/before"
    fingerprint "$plugin" > "$record/after"
    touch "$record/done"
    # Omarchy ships this file with escapes that jq would rewrite.
    if [[ -f /usr/share/omarchy/config/omarchy/shell.json ]]; then
        cp /usr/share/omarchy/config/omarchy/shell.json "$shell"
        run 3 ./install.sh --only jotdown --dry-run # This plugin list has no other entries.
        assert_report 'any(.actions[]; .key=="plugin" and .status=="pending")'
    fi
    jq -n '{plugins:[{id:"omarchy.audio"}],dock:{background:"auto"}}' > "$shell"
    apply ./install.sh --only jotdown
    jq -S '.dock.background="none" | .plugins += [{id:"example.other"}]' "$shell" > "$tmp/dock"
    cp "$tmp/dock" "$shell"
    chmod 640 "$shell"
    run 0 ./check.sh
    preview ./uninstall.sh
    assert_report 'any(.actions[]; .key=="plugin" and .status=="pending" and (.diff|contains("jotdown")))'
    jq -S '.dock.position="left"' "$tmp/dock" > "$shell"
    run 4 ./uninstall.sh --yes --expect-plan "$id"
    for edit in '.plugins[1].enabled=false' '.plugins += [.plugins[1]]'; do
        jq "$edit" "$tmp/dock" > "$shell"
        if [[ $edit == *enabled* ]]; then
            run 0 ./check.sh
            assert_report 'any(.actions[]; .key=="plugin" and .status=="preserved")'
        fi
        preview ./uninstall.sh
        assert_report '[.actions[] | select(.status=="preserved" and (.effect|contains("JotDown entry")))] | length==3'
    done
    jq -c . "$tmp/dock" > "$shell"
    preview ./uninstall.sh
    assert_report 'all(.actions[]; .status=="preserved")'
    cp "$tmp/dock" "$shell"
    # A link takes over like any other. Moving it aside brings the original back.
    mv "$shell" "$tmp/linked"
    ln -s "$tmp/linked" "$shell"
    run 0 ./check.sh
    assert_report 'any(.actions[]; .key=="plugin" and .status=="preserved")'
    apply ./uninstall.sh
    assert_report '(.applied|not) and all(.actions[]; .status=="preserved" and (.effect|contains("move it aside")))'
    rm "$shell"
    preview ./uninstall.sh
    assert_report 'all(.actions[]; .status=="pending")'
    run 3 ./install.sh --dry-run
    assert_report 'any(.actions[]; .key=="plugin" and .status=="conflict" and (.effect|contains("missing")) and (.effect|contains("undo")))'
    cp "$tmp/dock" "$shell"
    chmod 640 "$shell"
    # Another key of your own can open the same notes.
    cp "$keys" "$tmp/deck-keys"
    for edit in 's/SUPER + CTRL + J/SUPER + CTRL + U/' '$a o.bind("SUPER + CTRL + U", "Notes", { panel = "arpitjalan.jotdown" })'; do
        sed -i "$edit" "$keys"
        apply ./uninstall.sh
        assert_report '(.applied|not) and any(.actions[]; .key=="jotdown" and .status=="preserved" and (.effect|contains("opens JotDown")))'
        [[ -d $plugin ]]
        cp "$tmp/deck-keys" "$keys"
    done
    # The shell can stop before it lets go of the plugin.
    preview ./uninstall.sh
    fails=$HOME/.local/state/starbay-deck/plugin
    mv "$tmp/omarchy-shell" "$tmp/shell-works"
    printf '#!/bin/sh\n[ -d "%s/restored" ] || [ ! -f "%s/restored" ]\n' "$fails" "$fails" >"$tmp/omarchy-shell"
    chmod +x "$tmp/omarchy-shell"
    run 1 ./uninstall.sh --yes --expect-plan "$id"
    mv "$tmp/shell-works" "$tmp/omarchy-shell"
    [[ -d $fails ]]
    apply ./uninstall.sh
    assert_report '[.changes[].key]==["plugin","jotdown"]'
    jq 'del(.plugins[1])' "$tmp/dock" | cmp - "$shell"
    [[ $(stat -c %a "$shell") == 640 && ! -e $plugin ]]
    cmp "$STOCK" "$keys"

    # Omarchy can remove the plugin too. That is a choice, not damage.
    mkdir -p "$record" "$plugin"
    echo absent > "$record/before"
    fingerprint "$plugin" > "$record/after"
    touch "$record/done"
    apply ./install.sh --only jotdown
    rmdir "$plugin"
    jq '.dock.position="left" | del(.plugins[] | select(.id=="arpitjalan.jotdown"))' "$shell" >"$tmp/dock"
    cp "$tmp/dock" "$shell"
    run 0 ./check.sh
    assert_report 'any(.actions[]; .key=="jotdown" and .status=="preserved")'
    if ./check.sh | grep -q 'Capture a note'; then exit 1; fi
    apply ./uninstall.sh
    cmp "$tmp/dock" "$shell"
    cmp "$STOCK" "$keys"
    preview ./uninstall.sh
    assert_report '.actions==[]'
    rm "$shell"
)
echo "JotDown removal preserved later dock and plugin changes."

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
run 3 ./install.sh --flight-kit "$tmp/kit" --with-jotdown --dry-run
assert_report 'any(.actions[]; .key=="keys" and .status=="conflict" and (.effect|contains("undo")) and (.effect|contains("yourself")|not))'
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
