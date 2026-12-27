#!/usr/bin/env bash
# A fresh Deck and an independent, editable Flight Kit in a disposable home.
set -euo pipefail
cd "$(dirname "$0")/.."
source tests/cli.bash
export PATH="$tmp/bin:/usr/bin"
for command in curl sudo omarchy hyprctl pacman expac vercmp; do
    printf '#!/bin/bash\ntouch "$HOME/unexpected"\nexit 99\n' >"$tmp/bin/$command"
    chmod +x "$tmp/bin/$command"
done

# An empty home needs an Omarchy session, but no package or binding probes.
run 3 ./install.sh --dry-run
assert_report '.selection=="dawn,hatchway,dockside,comet,systems,systems-desktop,sunrise,afterglow"
   and [.actions[] | select(.key!="theme") | .key] == (.selection | split(","))'
assert_report 'has("packages")|not'
run 2 ./install.sh --flight-kit flight-kit --dry-run
assert_report '.message | contains("Copy it to a new directory")'
[[ -z $(ls -A "$HOME") ]]

# An active personal theme stays separate. Never switch to a linked theme.
export HYPRLAND_INSTANCE_SIGNATURE=synthetic
current="$HOME/.local/state/omarchy/current"
dawn="$HOME/.config/omarchy/themes/starship-dawn"
mkdir -p "${dawn%/*}/another-theme" "$HOME/flight-kit" "$HOME/.local/share/applications"
echo personal >"${dawn%/*}/another-theme/colors.toml"
echo launcher >"$HOME/.local/share/applications/personal.desktop"
printf '#!/bin/bash\ntouch "$HOME/unexpected"\n' >"$HOME/flight-kit/remove.sh"
chmod +x "$HOME/flight-kit/remove.sh"
mkdir -p "$current/theme" "${dawn%/*}" "$tmp/theme/backgrounds"
ln -s "$tmp/theme" "$dawn"
echo colors >"$dawn/colors.toml"
cp "$dawn/colors.toml" "$current/theme/"
touch "$current/background"
echo tokyo-night >"$current/theme.name"
run 3 ./install.sh --only dawn --dry-run
assert_report 'any(.actions[]; .key=="theme" and .status=="conflict")'
echo starship-dawn >"$current/theme.name"
apply ./install.sh --only dawn
assert_report '(.applied|not) and [.actions[].status]==["preserved","present"]'
[[ -L $dawn && ! -e $HOME/.local/state/starbay-deck ]]
[[ $(<"${dawn%/*}/another-theme/colors.toml") == personal ]]
[[ $(<"$HOME/.local/share/applications/personal.desktop") == launcher ]]
echo "Dawn-only inspection and personal theme ownership passed."

# All parts already exist. Checking and applying a switch between a fixed list
# and Deck's defaults must agree, even when no app needs to change.
mkdir -p "$HOME/.config/omarchy/plugins"/starbay.{hatchway,dockside,comet,systems}
ln -s "$tmp/theme" "${dawn%/*}/starship-afterglow"
touch "$HOME/.local/share/applications/starbay.systems.desktop"
echo '# Deck sunrise' >"$HOME/.bashrc"
mkdir -m 700 "$HOME/.local/state/starbay-deck"
echo 'dawn 1 1 1' >"$HOME/.local/state/starbay-deck/selection"
for choice in all dawn; do
    if [[ $choice == all ]]; then echo starship-afterglow >"$current/theme.name"; fi
    run 1 ./check.sh --only "$choice"
    assert_report '[.actions[] | select(.status=="pending") | .key]==["selection"]'
    apply ./install.sh --only "$choice"
    [[ $(<"$HOME/.local/state/starbay-deck/selection") == "$choice 1 1 1" ]]
    if [[ $choice == all ]]; then
        [[ $(<"$current/theme.name") == starship-afterglow ]]
        echo starship-dawn >"$current/theme.name"
    fi
done
rm -r "$HOME/.local/state/starbay-deck"

# Preview a real copy from a different working directory. Flight Kit scripts are
# never run, and neither malformed input nor a stale ID can start installation.
cat >"$tmp/bin/pacman" <<'SH'
#!/bin/bash
case $1 in
    -Qq) echo query >>"$HOME/queries"; echo mpv; if [[ -f $HOME/installed ]]; then echo tree; fi ;;
    -Q) [[ $2 == tree && -f $HOME/installed ]] ;;
    -T) [[ $2 == vulkan-driver ]] || touch "$HOME/unexpected"; [[ -f $HOME/driver ]] ;;
    -Sp)
        if [[ $* == *' -- github-cli lazydocker' ]]; then printf '%s\n' 'github-cli 1||' 'lazydocker 1||'; exit 0; fi
        if [[ $* == *' -- zed omazed' ]]; then printf '%s\n' 'zed 1||' 'omazed 1||'; exit 0; fi
        [[ $* == '-Sp --needed --print-format %n %v|%H|%P -- tree' ]] || exit 1
        if [[ -f $HOME/transaction ]]; then cat "$HOME/transaction"; else echo 'tree 1.0||'; fi ;;
    *) touch "$HOME/unexpected"; exit 1 ;;
esac
SH
repo=$PWD
cd "$HOME"
cp -R "$repo/flight-kit" "my flight kit"
flight_kit="$HOME/my flight kit"
file="$flight_kit/mpv/deck.conf"
player="$HOME/.config/mpv"
state="$HOME/.local/state/starbay-flight-kit"
install=("$repo/install.sh" --flight-kit "my flight kit" --skip-volume)
undo=("$repo/uninstall.sh" --flight-kit "$flight_kit")
echo 'touch "$HOME/unexpected"' >"$flight_kit/setup.sh"

# Bash read would otherwise silently drop embedded NULs in option names.
printf '%s\0%s\n' --keep -editor >"$flight_kit/options.list"
run 2 "${install[@]}" --dry-run

# Removing just the comment marker leaves a space. A copy edited on another
# machine may also have tabs or CRLF. Review the original bytes in either case.
sed 's/^# --/ --/; s/$/\r/' "$repo/flight-kit/options.list" >"$flight_kit/options.list"
printf '  # Video\r\n\t \r\n mpv \t\r\n' >"$flight_kit/packages.list"
preview "$repo/install.sh" --flight-kit "$flight_kit"
assert_report '.selection=="packages,mpv" and .packages.requested==["mpv"]'
printf '  # Video\r\n\t \r\n mpv\r\n' >"$flight_kit/packages.list"
run 4 "$repo/install.sh" --flight-kit "$flight_kit" --yes --expect-plan "$id"
cp "$repo/flight-kit/options.list" "$flight_kit/"

# Report the kit's package names independently of transaction metadata,
# including a blocked preview where pacman cannot choose a Vulkan driver.
: >"$flight_kit/packages.list"
preview "${install[@]}"
assert_report '.packages=={requested:[],missing:[]} and .actions==[]'
"${install[@]}" --dry-run >"$tmp/screen"
grep -Fq 'No packages listed' "$tmp/screen"
if grep -q 'is ready' "$tmp/screen"; then exit 1; fi
mkdir -p "$HOME/.config/zed"
echo '{}' >"$HOME/.config/zed/settings.json"
printf 'zed\nmpv\nomazed\n' >"$flight_kit/packages.list"
run 3 "$repo/check.sh" --flight-kit "$flight_kit" --skip-volume
assert_report '.actions[0].status=="waiting" and .packages=={requested:["zed","mpv","omazed"],missing:["zed","omazed"]}'
assert_report '.actions[0] | .reason=="missing-provider" and .requires=="vulkan-driver" and .elevation==null'

# A missing package can conflict with a different build or one of its
# providers, in either direction. Keep inspection entirely local.
cat >"$tmp/bin/expac" <<'SH'
#!/bin/bash
[[ -f $HOME/inventory ]] || exit 1
cat "$HOME/inventory"
SH
cat >"$tmp/bin/vercmp" <<'SH'
#!/bin/bash
case "$*" in
    '2 1') echo 1 ;;
    '2 2') echo 0 ;;
    '2 3') echo -1 ;;
    *) exit 1 ;;
esac
SH
run 3 "$repo/install.sh" --packages "$flight_kit/packages.list" --dry-run
waiting=$(jq -er .plan_id "$tmp/result")
touch "$HOME/driver"
echo 'mpv 2.0||' >"$HOME/inventory"
preview "$repo/install.sh" --packages "$flight_kit/dev/packages.list"
assert_report '.selection=="packages" and [.actions[].key]==["packages"] and
    .packages.requested==["github-cli","lazydocker"] and .packages.missing==.packages.requested'
preview "$repo/install.sh" --packages "$flight_kit/packages.list"
[[ $id != "$waiting" ]]
assert_report '.actions[0].elevation=={required:true,interactive:["omarchy","pkg","add","zed","omazed"],preview_again:true}'
rm "$HOME/driver" "$HOME/inventory"
echo tree >"$flight_kit/packages.list"
run 2 "${install[@]}" --dry-run
assert_report '.ready==false and (.message|contains("package conflicts"))'
echo 'mpv 2.0||' >"$HOME/inventory"
echo 'invalid' >"$HOME/transaction"
run 2 "${install[@]}" --dry-run
echo 'tree-beta 2||tree-api=2' >>"$HOME/inventory"
echo 'tree 1.0|tree-api>=4|' >"$HOME/transaction"
run 2 "${install[@]}" --dry-run
assert_report '.message|contains("compare package versions")'
echo 'tree 1.0|tree-api>=2|' >"$HOME/transaction"
run 3 "${install[@]}" --dry-run
assert_report '(.ready|not) and .actions[0].status=="conflict" and (.actions[0].effect|contains("tree-beta"))'
assert_report '.packages=={requested:["tree"],missing:["tree"]}'
echo 'tree 1.0|tree-api>=3|' >"$HOME/transaction"
preview "${install[@]}"
assert_report '.actions[0].diff=="tree 1.0"'
echo 'tree 1.0|tree-api<=1|' >"$HOME/transaction"
run 4 "${install[@]}" --yes --expect-plan "$id"
echo 'editor 1|tree|' >>"$HOME/inventory"
run 3 "${install[@]}" --dry-run
assert_report '.actions[0].status=="conflict" and (.actions[0].effect|contains("editor"))'

# An upgrade replaces its previous metadata. Shared provides are fine and
# a dependency that conflicts with its own virtual name is not a conflict.
echo 'mpv 2.0||' >"$HOME/inventory"
echo 'library 1|tree|shared' >>"$HOME/inventory"
printf '%s\n' 'library 2|shared|shared' 'tree 1.0||' >"$HOME/transaction"
preview "${install[@]}"
assert_report '.actions[0].diff=="library 2\ntree 1.0"'
assert_report '.packages=={requested:["tree"],missing:["tree"]}'
echo 'other 2||shared' >>"$HOME/inventory"
run 3 "${install[@]}" --yes --expect-plan "$id"
assert_report '.actions[0].status=="conflict" and (.actions[0].effect|contains("library"))'
[[ ! -e $state ]]
echo 'mpv 2.0||' >"$HOME/inventory"
rm "$HOME/transaction"
echo "Alternate builds, provider conflicts and dependency upgrades passed."

# A separate list never chooses app settings, claims a kit or touches a journal.
list="optional tools.list"
standalone=("$repo/install.sh" --packages "$list")
printf ' \tmpv \t' >"$list"
run 0 "$repo/check.sh" --packages "$list"
assert_report '.selection=="packages" and [.actions[].key]==["packages"] and
    .package_list==($ENV.HOME+"/optional tools.list") and .packages.missing==[] and (has("flight_kit")|not)'
run 2 "${install[@]}" --packages "$list" --dry-run
run 2 "${standalone[@]}" --only dawn --dry-run
run 2 "$repo/uninstall.sh" --packages "$list" --dry-run
ln -s "$list" "$HOME/list-link"
run 2 "$repo/check.sh" --packages list-link
printf 'mpv\0bad\n' >"$list"
run 2 "${standalone[@]}" --dry-run
echo tree >"$list"
preview "${standalone[@]}"
cp "$list" "$HOME/other.list"
run 4 "$repo/install.sh" --packages other.list --yes --expect-plan "$id"
echo '# edit' >>"$list"
run 4 "${standalone[@]}" --yes --expect-plan "$id"
[[ ! -e $state && ! -e $HOME/.local/state/starbay-deck && ! -e $player ]]

for invalid in '--noconfirm' '--remove' '-mpv' '$(touch "$HOME/unexpected")' 'two packages'; do
    echo "$invalid" >"$flight_kit/packages.list"
    run 2 "${install[@]}" --dry-run
done
printf '# Editor\nzed\n' >"$flight_kit/packages.list"
run 2 "${install[@]}" --dry-run
assert_report '.message | contains("packages.list:2") and contains("omazed")'
# In many languages é sorts between a and z.
echo café >"$flight_kit/packages.list"
run 2 env LC_ALL=en_US.UTF-8 "${install[@]}" --dry-run
assert_report '(.message | contains("packages.list:1")) and (.message | contains("café") | not)'
printf '# Video\nmpv\n\n mpv ' >"$flight_kit/packages.list"
run 2 "${install[@]}" --dry-run
assert_report '.message | contains("packages.list:4") and contains("line 2")'
echo mpv >"$flight_kit/packages.list"
run 2 "${install[@]}" --only mpv --dry-run
preview "${install[@]}"
assert_report '.selection=="packages,mpv" and [.actions[].key]==["packages","mpv","mpv_config"]'
assert_report 'any(.actions[]; .key=="mpv" and .source==($ENV.HOME + "/my flight kit/mpv/deck.conf"))'
assert_report 'any(.actions[]; .key=="mpv" and (.effect|contains("Hold the last frame")))'
assert_report '.flight_kit==($ENV.HOME + "/my flight kit")'
"${install[@]}" --dry-run >"$tmp/screen"
grep -Fq "Review ID  $id" "$tmp/screen"
grep -Fq 'linked settings' "$tmp/screen"
if grep -E -- '--keep-|--skip-volume|reload Hyprland' "$tmp/screen"; then exit 1; fi
echo --keep-terminal >>"$flight_kit/options.list"
run 4 "${install[@]}" --yes --expect-plan "$id"
for flag in --yes --archives '--skip-volume --keep-editor'; do
    printf '# My choices\n\n  %s\n' "$flag" >"$flight_kit/options.list"
    run 2 "${install[@]}" --dry-run
    assert_report '.message | contains("options.list:3")'
done
rm "$flight_kit/options.list"
preview "${install[@]}"
echo 'volume=32' >>"$file"
run 4 "${install[@]}" --yes --expect-plan "$id"
preview "${install[@]}"
assert_report 'any(.actions[]; .key=="mpv" and (.effect|contains("customized file")))'
echo tree >>"$flight_kit/packages.list"
run 4 "${install[@]}" --yes --expect-plan "$id"
preview "${install[@]}"
assert_report 'any(.actions[]; .key=="packages" and .diff=="tree 1.0")'
assert_report '.packages=={requested:["mpv","tree"],missing:["tree"]}'
[[ ! -e $player && ! -e $state ]]
# Upgrading something that was already here doesn't make it Deck's.
printf '%s\n' 'mpv 2.1||' 'tree 1.0||' >"$HOME/transaction"
preview "${install[@]}"

# Change only the bytes during the transaction. The link itself still points
# at the reviewed path. No settings should have been published when we stop.
cat >"$tmp/bin/sudo" <<'SH'
#!/bin/bash
[[ $* == '-n pacman -S --noconfirm --needed -- tree' ]] || exit 1
touch "$HOME/installed"
echo 'volume=37' >>"$HOME/my flight kit/mpv/deck.conf"
SH
: >"$HOME/queries"
run 4 "${install[@]}" --yes --expect-plan "$id"
assert_report '.status=="stale" and (.message | contains("mpv/deck.conf"))'
[[ $(wc -l <"$HOME/queries") == 1 ]] # Recovery uses the locked review's inventory.
[[ -f $HOME/installed && ! -e $player && -f $state/flight-kit ]]
apply "${undo[@]}"
assert_report 'has("packages")|not'
[[ ! -e $state/flight-kit && -f $file ]]
[[ $(<"$state/packages") == tree ]]
rm "$state/packages" "$HOME/installed" "$HOME/transaction"
echo "An edit during package installation stopped setup before linking."

echo mpv >"$flight_kit/packages.list"

: >"$HOME/queries"
chmod 400 "$flight_kit/packages.list"
apply "${install[@]}"
[[ $(stat -c %a "$flight_kit/packages.list") == 400 ]]
chmod 600 "$flight_kit/packages.list"
[[ $(wc -l <"$HOME/queries") == 3 ]] # Preview, locked review, verification.
assert_report '.packages=={requested:["mpv"],missing:[]}'
[[ -L $player/deck.conf && $player/deck.conf -ef $file ]]
cp -a "$state" "$tmp/before"
cat >"$tmp/bin/sudo" <<'SH'
#!/bin/bash
[[ $* == '-n pacman -S --noconfirm --needed -- tree' ]] || exit 1
if [[ -f $HOME/deny ]]; then exit 1; fi
touch "$HOME/installed"
if [[ -f $HOME/edit ]]; then echo '# edited' >>"$HOME/optional tools.list"; fi
SH
touch "$HOME/deny"
preview "${standalone[@]}"
run 3 "${standalone[@]}" --yes --expect-plan "$id"
assert_report '.status=="waiting" and (.message|contains("omarchy pkg add tree"))'
[[ ! -e $HOME/installed ]]
rm "$HOME/deny"
touch "$HOME/edit"
preview "${standalone[@]}"
run 4 "${standalone[@]}" --yes --expect-plan "$id"
assert_report '.status=="stale"'
rm "$HOME/edit" "$HOME/installed"
apply "${standalone[@]}"
assert_report '.applied and .packages=={requested:["tree"],missing:[]} and [.changes[].key]==["packages"]'
: >"$HOME/queries"
apply "${standalone[@]}"
[[ $(wc -l <"$HOME/queries") == 2 ]] # No changes to verify.
assert_report '(.applied|not) and .changes==[]'
diff -r "$tmp/before" "$state"
[[ ! -e $HOME/.local/state/starbay-deck ]]
echo 'Independent package list, stale review and existing kit ownership passed.'
echo 'volume=41' >>"$file"
grep -Fxq 'volume=41' "$player/deck.conf"
run 0 "$repo/check.sh" --flight-kit "$flight_kit"
assert_report '.packages=={requested:["mpv"],missing:[]}'
apply "$repo/install.sh" --flight-kit "$flight_kit"
assert_report '(.applied|not) and .changes==[]'
run 2 "$repo/uninstall.sh" --flight-kit "$tmp/other" --dry-run
assert_report '.status=="other-kit" and (.ready|not)'
jq -e --arg kit "$flight_kit" '.message|contains($kit)' "$tmp/result" >/dev/null
cp -R "$flight_kit" "$tmp/recovered kit"
run 2 "$repo/check.sh" --flight-kit "$tmp/recovered kit"
assert_report '.status=="other-kit" and (.ready|not) and (has("flight_kit")|not)'
[[ $player/deck.conf -ef $file ]]
apply "$repo/uninstall.sh"
[[ -L $player/deck.conf && -L $dawn ]]
jq -e --arg kit "$flight_kit" '.also_recorded==["./uninstall.sh","--flight-kit",$kit,"--dry-run"]' "$tmp/result" >/dev/null
"${cli_env[@]}" "$repo/uninstall.sh" --dry-run >"$tmp/screen"
grep -Fxq "  ./uninstall.sh --flight-kit $(printf %q "$flight_kit") --dry-run" "$tmp/screen"
if grep -q 'Nothing left' "$tmp/screen"; then exit 1; fi
# A moved kit can leave a link behind. Its old path still previews undo.
mv "$flight_kit" "$tmp/moved kit"
ln -s "$tmp/moved kit" "$flight_kit"
preview "${undo[@]}"
run 2 "$repo/uninstall.sh" --flight-kit "$tmp/moved kit" --dry-run
rm "$flight_kit"
preview "${undo[@]}"
mv "$tmp/moved kit" "$flight_kit"
# The other scope is named after a kit's undo too.
mkdir -p -m 700 "$HOME/.local/state/starbay-deck"
mkdir "$HOME/.local/state/starbay-deck/dawn"
echo absent >"$HOME/.local/state/starbay-deck/dawn/before"
preview "${undo[@]}"
assert_report '.also_recorded==["./uninstall.sh","--dry-run"]'
rm -r "$HOME/.local/state/starbay-deck"
legacy="$HOME/.local/state/starbase-flight-kit"
mv "$state" "$legacy"
run 0 "$repo/check.sh" --flight-kit "$flight_kit"
apply "${undo[@]}"
[[ ! -e $state && ! -e $legacy/flight-kit ]]
mkdir -m 700 "$state"
[[ ! -L $player/deck.conf && ! -e $player/mpv.conf && -f $file && -L $dawn ]]
grep -Fxq 'volume=41' "$file"

# A stopped package command can leave no files to restore. The kit can
# still be disconnected without deleting its source directory or package log.
printf '%s\0' "$flight_kit" >"$state/flight-kit"
echo "packages 1 1 0" >"$state/selection"
echo mpv >"$state/packages"
apply "${undo[@]}"
assert_report '.applied and [.changes[].key]==["selection"]'
[[ ! -e $state/flight-kit && ! -e $state/selection && -f $file ]]

# If someone replaces a managed link, keep it and the include that needs it.
apply "${install[@]}"
preview "${undo[@]}"
cp "$file" "$tmp/other"
ln -sfn "$tmp/other" "$player/deck.conf"
run 4 "${undo[@]}" --yes --expect-plan "$id"
apply "${undo[@]}"
assert_report 'all(.actions[] | select(.key!="packages"); .status=="preserved")'
[[ $player/deck.conf -ef $tmp/other && -f $player/mpv.conf ]]
echo "Copied Flight Kit, package edits, live settings, stale plans and independent removal passed."
