#!/usr/bin/env bash
# Hatchway, Dockside and Comet arrive turned off, and undo never takes one that
# is in use or that you changed. Stand-ins by default. --online gets the real ones.
set -euo pipefail
cd "$(dirname "$0")/.."
source tests/cli.bash
online=0
if [[ ${1:-} == --online ]]; then online=1; fi
export GIT_CONFIG_GLOBAL=/dev/null GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
names=(hatchway dockside comet)
folder="$HOME/.config/omarchy/plugins"
shell="$HOME/.config/omarchy/shell.json"
hypr="$HOME/.config/hypr"
state="$HOME/.local/state/starbay-deck"
mkdir -p "$folder" "$hypr"
settings() { jq -cn --argjson more "$1" '{version:1,plugins:[]} + $more' >"$shell"; }
settings '{}'
echo '-- mine' >"$hypr/hyprland.lua"

# Omarchy's switch, without a session.
cat >"$tmp/bin/omarchy" <<'SH'
#!/bin/bash
folder="$HOME/.config/omarchy/plugins" shell="$HOME/.config/omarchy/shell.json"
change() { jq "$@" "$shell" >"$shell.new" && mv "$shell.new" "$shell"; }
case "$*" in
    'plugin list --json')
        for path in "$folder"/*/manifest.json; do
            if [[ -f $path ]]; then jq --slurpfile s "$shell" '{id, enabled: (.id as $id | any($s[0].plugins[]; .id == $id))}' "$path"; fi
        done | jq -s . ;;
    'plugin enable '*)
        if [[ -x $HOME/meanwhile ]]; then "$HOME/meanwhile"; fi
        # Whatever a plugin starts must not keep Deck's lock.
        if [[ -e /proc/$$/fd/9 ]]; then touch "$HOME/unexpected"; fi
        if [[ ! -e $HOME/fail-enable ]]; then change --arg id "$3" '.plugins += [{id:$id}]'; fi ;;
    'plugin disable '*) change --arg id "$3" '.plugins -= [{id:$id}]' ;;
    *) exit 1 ;;
esac
SH
# Its shell can still use other settings than the file has.
cat >"$tmp/bin/omarchy-shell" <<'SH'
#!/bin/bash
if [[ $* == 'shell listShellConfig' ]]; then echo query >>"$HOME/shell-queries"; fi
if [[ $* != 'shell listShellConfig' ]]; then echo "$*" >>"$HOME/rescans"
elif [[ -e $HOME/fail-shell ]]; then exit 1
elif [[ -f $HOME/live ]]; then cat "$HOME/live"
else exit 1; fi
SH
# A key counts once Hyprland has loaded it.
cat >"$tmp/bin/hyprctl" <<'SH'
#!/bin/bash
hypr="$HOME/.config/hypr"
if [[ $1 == reload ]]; then
    if [[ -e $HOME/fail-reload ]]; then exit 1; fi
    rm -f "$HOME/loaded"
    if [[ -f $hypr/hatchway.lua ]] && grep -q hatchway "$hypr/hyprland.lua"; then touch "$HOME/loaded"; fi
elif [[ -e $HOME/fail-binds ]]; then echo "Couldn't connect"; exit 1
elif [[ -f $HOME/binds ]]; then cat "$HOME/binds"
elif [[ -f $HOME/loaded ]]; then echo '[{"submap":"","arg":"12","description":"Hatchway launcher"}]'
else echo '[]'; fi
SH
printf '#!/bin/bash\n[[ $* == -Qq ]]\n' >"$tmp/bin/pacman"
chmod +x "$tmp/bin"/*
if ! command -v omarchy-plugin-validate >/dev/null; then
    printf '#!/bin/bash\njq -e .id "$1/manifest.json" >/dev/null\n' >"$tmp/bin/omarchy-plugin-validate"
    chmod +x "$tmp/bin/omarchy-plugin-validate"
fi
export PATH="$tmp/bin:$PATH"

all_off() { [[ $(jq '.plugins | length' "$shell") == 0 ]]; }
empty() { [[ -z $(find "$@" -mindepth 1 -print -quit) ]]; }
leftovers() { find "$HOME/.config/omarchy" -maxdepth 2 -name '.deck.*' -print -quit; }
own() { git -C "$folder/starbay.$1" "${@:2}"; }
# What does the last report say about one plugin?
says() { jq -e --arg key "$1" --arg status "$2" --arg text "$3" 'any(.actions[]; .key == $key and .status == $status and (.effect | contains($text)))' "$tmp/result" >/dev/null; }

# Nothing of yours may take part in a clone. The runner fails on this file.
hostile="$tmp/hostile"
mkdir -p "$hostile/template/hooks"
printf '#!/bin/bash\ntouch "$HOME/unexpected"\n' >"$hostile/program"
chmod +x "$hostile/program"
cp "$hostile/program" "$hostile/template/hooks/post-checkout"
echo '* filter=bad ident' >"$hostile/attributes"
cat >"$hostile/config" <<CONFIG
[init]
	templateDir = $hostile/template
[core]
	attributesFile = $hostile/attributes
	fsmonitor = $hostile/program
[filter "bad"]
	smudge = $hostile/program
	clean = $hostile/program
	required = true
[url "file:///nowhere/"]
	insteadOf = https://github.com/
CONFIG
cp "$hostile/config" "$HOME/.gitconfig"
git init --quiet "$tmp/elsewhere"
cli_env=(env -u GIT_CONFIG_GLOBAL "GIT_DIR=$tmp/elsewhere/.git" "GIT_WORK_TREE=$tmp/elsewhere" "GIT_INDEX_FILE=$tmp/elsewhere/index")

if (( online )); then
    source lib/plugins.sh
    current="$HOME/.local/state/omarchy/current"
    mkdir -p "$current"
    echo starship-dawn >"$current/theme.name"
    apply ./install.sh --only hatchway,dockside,comet,systems,systems-desktop,sunrise,afterglow
    assert_report '.applied and [.changes[].key] == (.selection | split(","))'
    [[ -s $folder/starbay.systems/manifest.json && -s $HOME/.local/share/deck/systems-desktop/tools/desktop.py &&
       ! -e $HOME/.local/share/applications/starbay.systems.desktop && ! -e $HOME/.bashrc &&
       -s $HOME/.local/share/deck/sunrise.bash && -s $HOME/.config/omarchy/themes/starship-afterglow/colors.toml &&
       $(<"$current/theme.name") == starship-dawn ]]
    for name in "${names[@]}"; do
        path="$folder/starbay.$name"
        [[ $(git -C "$path" remote get-url origin) == "https://github.com/starbayhq/$name.git" &&
           $(git -C "$path" rev-parse HEAD) == "${plugin_commit[$name]}" &&
           $(git -C "$path" symbolic-ref HEAD) == refs/heads/main && -z $(git -C "$path" status --porcelain --ignored) ]]
    done
    all_off
    run 0 ./check.sh
    # What omarchy plugin update does. Undo knows the newer commits are public.
    for name in "${names[@]}"; do
        own "$name" fetch --quiet origin HEAD
        own "$name" merge --quiet --ff-only FETCH_HEAD
        [[ $(own "$name" rev-parse HEAD) == "$(own "$name" rev-parse FETCH_HEAD)" ]]
    done
    run 0 ./check.sh
    assert_report 'all(.actions[]; .status == "present")'
    ./enable.sh systems --yes
    echo starship-afterglow >"$current/theme.name"
    preview ./uninstall.sh
    assert_report '[.actions[] | select(.status=="preserved") | .key] == ["systems","afterglow"]'
    omarchy plugin disable starbay.systems
    echo starship-dawn >"$current/theme.name"
    apply ./uninstall.sh
    [[ -z $(ls -A "$folder") && -z $(ls -A "$HOME/.local/share/deck") && ! -e $HOME/.config/omarchy/themes/starship-afterglow ]]
    echo "Published plugins, desktop package, greeting and theme passed install, activation guards and undo."
    exit 0
fi

# Run a copy of Deck whose reviewed commits are those of the stand-ins. Each
# repository has a newer commit that nobody has reviewed.
deck="$tmp/deck"
mkdir "$deck" "$tmp/bundles"
cp -R -- *.sh lib config flight-kit themes "$deck/"
for name in "${names[@]}"; do
    repo="$tmp/$name"
    git init --quiet --initial-branch=main "$repo"
    mkdir "$repo/bin"
    jq -n --arg id "starbay.$name" '{schemaVersion:1,id:$id,name:$id,version:"1",kinds:["service"],entryPoints:{service:"Main.qml"}}' >"$repo/manifest.json"
    echo 'Item {}' >"$repo/Main.qml"
    echo CLAUDE.md >"$repo/.gitignore"
    echo 'Main.qml filter=bad' >"$repo/.gitattributes" # Like filter=lfs, it runs whatever your settings say.
    cat >"$repo/bin/$name" <<'SH'
#!/bin/bash
name=${0##*/} self=$(readlink -f "$0") hypr="$HOME/.config/hypr"
echo "$name $*" >>"$HOME/setup"
if [[ -e /proc/$$/fd/9 ]]; then touch "$HOME/unexpected"; fi
if [[ -e $HOME/fail-$name-$1 ]]; then exit 1; fi
case "$*" in
    install)
        mkdir -p "$HOME/.local/bin"
        ln -sfn "$self" "$HOME/.local/bin/$name"
        omarchy plugin enable "starbay.$name"
        if [[ $name == comet ]]; then
            if [[ -e $HOME/fail-drawing ]]; then exit 1; fi
            if [[ -e $HOME/unfinished ]]; then exit 0; fi
            touch "$HOME/drawn"
        fi ;;
    status) if [[ -e $HOME/drawn ]]; then echo 'Comet is on.'; else echo "Comet is on, but your cursor isn't drawn yet."; fi ;;
    'setup hyprland --yes')
        [[ -f $hypr/hatchway.lua ]] || echo '-- key' >"$hypr/hatchway.lua"
        grep -q hatchway "$hypr/hyprland.lua" || printf '\nrequire("hypr.hatchway")\n' >>"$hypr/hyprland.lua"
        hyprctl reload ;;
    'call system.info') echo '{"data":{"ready":true}}' ;;
    uninstall)
        omarchy plugin disable "starbay.$name"
        rm -f "$HOME/.local/bin/$name" "$HOME/drawn"
        if [[ $name == hatchway && -f $hypr/hatchway.lua ]]; then
            sed -i --follow-symlinks '/hypr\.hatchway")$/d' "$hypr/hyprland.lua"
            if ! grep -q hypr.hatchway "$hypr/hyprland.lua"; then rm "$hypr/hatchway.lua"; fi
            hyprctl reload
        fi
        rm -rf "${self%/bin/*}" ;;
esac
SH
    chmod +x "$repo/bin/$name"
    git -C "$repo" add -A
    git -C "$repo" commit --quiet -m first
    sed -i -E "s/^(    \[$name\]=)[0-9a-f]{40}$/\1$(git -C "$repo" rev-parse HEAD)/" "$deck/lib/plugins.sh"
    echo '// not reviewed' >>"$repo/Main.qml"
    git -C "$repo" commit --quiet -am second
    git -C "$repo" branch next
    git -C "$repo" bundle create --quiet "$tmp/bundles/$name.bundle" main next
done
cd "$deck"
source lib/plugins.sh
install=(./install.sh --only hatchway,dockside,comet --archives "$tmp/bundles")
comet=(./install.sh --only comet --archives "$tmp/bundles")
# What omarchy plugin update does with the published repository. Your Git settings
# can send it over SSH.
update() {
    local from=https://github.com/
    if [[ $1 == dockside ]]; then from=git@github.com:; fi
    own "$1" fetch --quiet "$tmp/$1" HEAD
    sed -i "s#\t[^\t]*\$#\t${from}starbayhq/$1#" "$folder/starbay.$1/.git/FETCH_HEAD"
    own "$1" merge --quiet --ff-only FETCH_HEAD
}

# A broken unrelated manifest must not hide a later plugin in a custom folder.
mkdir "$folder"/{broken,"my plugin"}
echo '{' >"$folder/broken/manifest.json"
echo '{"id":"starbay.comet"}' >"$folder/my plugin/manifest.json"
preview "${install[@]}"
assert_report 'any(.actions[]; .key=="comet" and .status=="preserved" and (.target|endswith("/my plugin")))'
rm -r "$folder"/{broken,"my plugin"}

# Turned off, complete, and ready for Omarchy's own update command.
: >"$HOME/shell-queries"
preview "${install[@]}"
[[ $(wc -l <"$HOME/shell-queries") == 1 ]]
apply "${install[@]}"
assert_report '[.changes[].key] == ["hatchway","dockside","comet"]'
all_off
for name in "${names[@]}"; do
    [[ $(own "$name" remote get-url origin) == "https://github.com/starbayhq/$name.git" &&
       $(own "$name" rev-parse HEAD) == "${plugin_commit[$name]}" && -z $(own "$name" status --porcelain) &&
       $(own "$name" cat-file --batch-all-objects --batch-check | grep -c ' commit ') == 1 ]]
done
[[ -z $(leftovers) && -s $HOME/rescans && -z $(ls -A "$folder/starbay.comet/.git/hooks" 2>/dev/null) ]]
run 0 ./check.sh
assert_report 'all(.actions[]; .status == "present" and .drift == null)'
preview "${install[@]}"
assert_report '[.actions[].status] | unique == ["present"]'
apply ./uninstall.sh
[[ -z $(ls -A "$folder") ]]
echo "Passed turned off by default, whatever your Git settings are."

# Omarchy would start a plugin that its settings already name.
for more in '{"plugins":[{"id":"starbay.comet"}]}' '{"bar":{"id":"starbay.comet"}}' \
    '{"bar":{"layout":{"left":["starbay.comet"]}}}' '{"bar":{"layout":{"right":[{"id":"starbay.comet"}]}}}'; do
    settings "$more"
    preview "${comet[@]}"
    says comet preserved 'would start at once'
done
# The running shell can be ahead of the file.
mv "$shell" "$HOME/live"
settings '{}'
preview "${comet[@]}"
says comet preserved 'would start at once'
rm "$HOME/live"
for text in '{"plugins":' '[]' '{} {}'; do
    echo "$text" >"$shell"
    run 3 "${comet[@]}" --dry-run
    says comet conflict "can't tell whether Comet would start at once"
done
settings '{}'
# A desktop is running, but its shell doesn't answer. The file may be behind.
touch "$HOME/fail-shell"
cli_env+=(WAYLAND_DISPLAY=wayland-1)
run 3 "${comet[@]}" --dry-run
says comet conflict 'omarchy-shell shell ping'
unset 'cli_env[-1]'
preview "${comet[@]}"
rm "$HOME/fail-shell"
settings '{"plugins":[{"id":"starbay.comet"}],"disabledPlugins":["starbay.comet"]}'
preview "${comet[@]}"
says comet pending 'stays off'
empty "$folder"
settings '{}'
# That can also happen while the plugin downloads.
preview "${comet[@]}"
cat >"$tmp/bin/git" <<'SH'
#!/bin/bash
if [[ " $* " == *' reset '* ]]; then echo '{"plugins":[{"id":"starbay.comet"}]}' >"$HOME/.config/omarchy/shell.json"; fi
exec /usr/bin/git "$@"
SH
chmod +x "$tmp/bin/git"
run 4 "${comet[@]}" --yes --expect-plan "$id"
rm "$tmp/bin/git"
[[ -z $(ls -A "$folder") && -z $(leftovers) ]]
settings '{}'
# Your own copy can arrive then too, or after an interruption.
ln -s "$tmp/comet" "$folder/starbay.comet.dev-1"
preview "${comet[@]}"
says comet preserved 'Keep your own copy'
unlink "$folder/starbay.comet.dev-1"
apply ./uninstall.sh
# In the last moment, Deck can only say so.
preview "${comet[@]}"
cat >"$tmp/bin/mv" <<'SH'
#!/bin/bash
/usr/bin/mv "$@" || exit
if [[ ${!#} == */plugins/starbay.comet ]]; then echo '{"plugins":[{"id":"starbay.comet"}]}' >"$HOME/live"; fi
SH
chmod +x "$tmp/bin/mv"
run 3 "${comet[@]}" --yes --expect-plan "$id"
grep -Fq 'run omarchy plugin disable starbay.comet' "$tmp/log"
rm "$tmp/bin/mv" "$HOME/live"
apply ./uninstall.sh
echo "Passed settings that already name a plugin."

# Nobody turns on a plugin by accident, and one problem doesn't stop the rest.
enable() { local want=$1 rc=0; shift; ./enable.sh "$@" >"$tmp/out" 2>&1 </dev/null || rc=$?; [[ $rc == "$want" && ! -e $HOME/unexpected ]] || { cat "$tmp/out" >&2; echo "Expected $want, got $rc" >&2; exit 1; }; }
enable 3 all --yes
grep -Fq 'No Deck plugins installed.' "$tmp/out"
apply "${install[@]}"
enable 2 all
enable 2 unknown
enable 0
grep -Eq 'Hatchway +off' "$tmp/out"
all_off
[[ ! -e $HOME/setup ]]
exec 8<"$HOME"
flock 8
enable 4 comet --yes
exec 8<&-
# It adds its cursors to a folder there, which can be yours.
mkdir -p "$tmp/icons" "$HOME/.local/share"
ln -s "$tmp/icons" "$HOME/.local/share/icons"
enable 3 comet --yes
grep -Fq 'add its cursors to your linked' "$tmp/out"
rm "$HOME/.local/share/icons"
[[ ! -e $HOME/setup ]]
# An enabled plugin can still report that the cursor isn't drawn.
touch "$HOME/unfinished"
enable 3 comet --yes
grep -Fq 'Needs a look: Comet' "$tmp/out"
omarchy plugin disable starbay.comet
rm "$HOME/unfinished" "$HOME/setup"
enable 0 comet --yes
grep -Fq 'what Deck added, run ./uninstall.sh --dry-run.' "$tmp/out"
[[ $(<"$HOME/setup") == $'comet install\ncomet status' && $(jq -c .plugins "$shell") == '[{"id":"starbay.comet"}]' ]]
touch "$HOME/fail-hatchway-setup"
enable 3 all --yes
grep -Fq "Needs a look: Hatchway. See the messages above, then run ./enable.sh hatchway again." "$tmp/out"
[[ $(jq '.plugins | length' "$shell") == 3 ]]
# The same command finishes the job. Nothing has to be turned off first.
rm "$HOME/fail-hatchway-setup"
touch "$HOME/fail-reload"
enable 3 hatchway --yes
[[ -f $hypr/hatchway.lua ]]
rm "$HOME/fail-reload"
echo '[]' >"$HOME/binds" # The file is there, but has no key in it.
enable 3 hatchway --yes
grep -Fq 'Hyprland still has no key for Hatchway.' "$tmp/out"
rm "$HOME/binds" "$HOME/loaded"
touch "$HOME/fail-hatchway-call"
enable 3 hatchway --yes
grep -Fq 'Is on, but has no key yet.' "$tmp/out"
grep -Fq 'Run omarchy restart shell.' "$tmp/out"
[[ -f $hypr/hatchway.lua && $(grep -c 'hatchway install' "$HOME/setup") == 1 ]]
enable 3 hatchway --yes
rm "$HOME/fail-hatchway-call" "$HOME/drawn"
touch "$HOME/fail-drawing"
enable 3 comet --yes
grep -Fq "hasn't drawn your cursor yet. Tries again, and adds the comet command" "$tmp/out"
rm "$HOME/fail-drawing"
# Trying again is no reason to look less closely.
drawn=$(grep -c 'comet install' "$HOME/setup")
ln -s "$tmp/icons" "$HOME/.local/share/icons"
enable 3 comet --yes
grep -Fq 'add its cursors to your linked' "$tmp/out"
[[ $(grep -c 'comet install' "$HOME/setup") == "$drawn" ]]
rm "$HOME/.local/share/icons"
enable 0 comet --yes
enable 0 all --yes
[[ $(grep -c 'already on' "$tmp/out") == 3 && $(grep -c 'hypr.hatchway' "$hypr/hyprland.lua") == 1 ]]
run 0 ./check.sh
echo "Passed turning them on."

# Undo leaves what is in use, and says how to finish.
apply ./uninstall.sh
assert_report '[.actions[].status] == ["preserved","preserved","preserved"] and all(.actions[]; .effect | contains("turned on"))'
settings '{"bar":{"layout":{"left":["starbay.comet"]}}}'
preview ./uninstall.sh
says comet preserved 'Comet is turned on'
says hatchway preserved 'still set up. To finish, run ~/.config/omarchy/plugins/starbay.hatchway/bin/hatchway uninstall'
./uninstall.sh --dry-run >"$tmp/out"
grep -Fq 'starbay.comet/bin/comet uninstall' "$tmp/out"
says dockside pending 'Remove this unchanged'
echo '{' >"$shell"
preview ./uninstall.sh
assert_report 'all(.actions[]; .status == "preserved" and (.effect | contains("tell whether")))'
settings '{}'
# Their own removal takes the command, the key and the folder. Hatchway keeps its
# key while a line of yours loads it, and that doesn't hold up undo.
sed -i 's/^require("hypr.hatchway")$/& -- launcher/' "$hypr/hyprland.lua"
"$folder/starbay.hatchway/bin/hatchway" uninstall
"$folder/starbay.comet/bin/comet" uninstall
apply ./uninstall.sh
empty "$folder" "$HOME/.local/bin" "$state"
[[ -f $hypr/hatchway.lua ]]
rm "$hypr/hatchway.lua"
sed -i '/-- launcher$/d' "$hypr/hyprland.lua"
hyprctl reload
[[ ! -e $hypr/hatchway.lua && $(grep -v '^$' "$hypr/hyprland.lua") == '-- mine' ]]
echo "Passed undo of what is in use."

# Setup never writes through a link of yours, or over a command of yours.
apply "${install[@]}"
rm -f "$HOME/setup"
ln -s "$tmp/mine" "$HOME/.local/bin/comet"
mv "$hypr/hyprland.lua" "$tmp/dotfile"
ln -s "$tmp/dotfile" "$hypr/hyprland.lua"
cp "$tmp/dotfile" "$tmp/dotfile.before"
enable 3 all --yes
grep -Fq 'Move it aside so that Comet can add its own command there.' "$tmp/out"
grep -Fq 'setup hyprland --print' "$tmp/out"
[[ $(readlink "$HOME/.local/bin/comet") == "$tmp/mine" && ! -e $hypr/hatchway.lua ]]
cmp "$tmp/dotfile" "$tmp/dotfile.before"
[[ $(jq -c '[.plugins[].id]' "$shell") == '["starbay.hatchway","starbay.dockside"]' ]]
# Only a key that opens it counts. One of your own is enough.
echo '[{"submap":"","arg":"12","description":"Show Hatchway documentation"}]' >"$HOME/binds"
enable 0 hatchway --yes
grep -Fq 'has no key yet' "$tmp/out"
echo '[{"submap":"","arg":"hatchway toggle","description":"Find"}]' >"$HOME/binds"
enable 0 hatchway --yes
grep -Fq 'Hatchway is already on.' "$tmp/out"
rm "$HOME/binds"
omarchy plugin disable starbay.hatchway
mv "$hypr/hyprland.lua" "$tmp/link"
cp "$tmp/dotfile" "$hypr/hyprland.lua"
# You agreed to keep your key. Don't add another if Hyprland says less later.
for change in 'touch "$HOME/fail-binds"' 'echo "[]" >"$HOME/binds"'; do
    echo '[{"submap":"","arg":"hatchway toggle","description":"Find"}]' >"$HOME/binds"
    printf '#!/bin/bash\n%s\n' "$change" >"$HOME/meanwhile"
    chmod +x "$HOME/meanwhile"
    enable 3 hatchway --yes
    grep -Fq 'Keeps the key you already have' "$tmp/out"
    grep -Fq "Hatchway's key was left alone" "$tmp/out"
    [[ ! -e $hypr/hatchway.lua ]]
    cmp "$hypr/hyprland.lua" "$tmp/dotfile.before"
    rm -f "$HOME/meanwhile" "$HOME/binds"
    omarchy plugin disable starbay.hatchway
    if [[ -e $HOME/fail-binds ]]; then
        enable 3 hatchway --yes
        grep -Fq "Hyprland doesn't say which keys you have" "$tmp/out"
        rm "$HOME/fail-binds"
    fi
done
mv "$tmp/link" "$hypr/hyprland.lua"
omarchy plugin enable starbay.hatchway
# Do what it says. The way out that undo names then leaves your link alone.
echo '-- key' >"$hypr/hatchway.lua"
echo 'require("hypr.hatchway")' >>"$tmp/dotfile"
hyprctl reload
enable 0 hatchway --yes
omarchy plugin disable starbay.hatchway
preview ./uninstall.sh
says hatchway preserved 'still set up. To finish, run ~/.config/omarchy/plugins/starbay.hatchway/bin/hatchway uninstall'
"$folder/starbay.hatchway/bin/hatchway" uninstall
[[ -L $hypr/hyprland.lua && ! -e $hypr/hatchway.lua ]]
cmp "$tmp/dotfile" "$tmp/dotfile.before"
rm "$HOME/.local/bin/comet" "$hypr/hyprland.lua"
mv "$tmp/dotfile" "$hypr/hyprland.lua"
omarchy plugin disable starbay.dockside
apply ./uninstall.sh
apply "${install[@]}"
# A linked folder for commands is yours too, and so is a link you make meanwhile.
mv "$HOME/.local/bin" "$tmp/commands"
ln -s "$tmp/commands" "$HOME/.local/bin"
enable 3 comet --yes
grep -Fq "add its command to your linked $HOME/.local/bin" "$tmp/out"
empty "$tmp/commands"
rm "$HOME/.local/bin"
mv "$tmp/commands" "$HOME/.local/bin"
printf '#!/bin/bash\nln -s "%s" "$HOME/.local/bin/comet"\n' "$tmp/mine" >"$HOME/meanwhile"
chmod +x "$HOME/meanwhile"
enable 3 dockside comet --yes
[[ $(readlink "$HOME/.local/bin/comet") == "$tmp/mine" ]]
rm "$HOME/meanwhile" "$HOME/.local/bin/comet"
XDG_CONFIG_HOME="$tmp/other" enable 2 hatchway --yes
# Its own setup only knows its own folder.
mv "$folder/starbay.comet" "$folder/cursor"
enable 3 comet --yes
grep -Fq 'Rename that folder to starbay.comet' "$tmp/out"
mv "$folder/cursor" "$folder/starbay.comet.dev-1"
enable 3 comet --yes
grep -Fq 'Rename that folder to starbay.comet' "$tmp/out"
mv "$folder/starbay.comet.dev-1" "$folder/starbay.comet"
# The ID counts, not the name of the folder. Two copies are one too many.
cp -R "$folder/starbay.comet" "$folder/another"
enable 3 comet --yes
grep -Fq 'in more than one folder' "$tmp/out"
rm -rf "$folder/another"
# Omarchy has the last word.
touch "$HOME/fail-enable"
enable 3 comet --yes
grep -Fq 'Omarchy did not turn on Comet.' "$tmp/out"
rm "$HOME/fail-enable" "$HOME/.local/bin/comet"
omarchy plugin disable starbay.dockside
apply ./uninstall.sh
[[ -z $(ls -A "$folder") ]]
echo "Passed links and copies of your own."

# Whatever you changed in a checkout makes it yours. Undo what `mine` did with
# `theirs`, and Deck can remove it again.
kept() {
    local what=$1 text=${2:-edited or replaced}
    apply ./uninstall.sh
    says comet preserved "$text" || { echo "Undo did not keep $what." >&2; cat "$tmp/result" >&2; exit 1; }
    [[ -d $folder/starbay.comet && -d $state/comet && -z $(leftovers) ]]
}
# Without a trace of what `mine` did, Deck can remove it.
theirs() {
    own comet reflog expire --expire=now --all
    own comet prune --expire=now
    preview ./uninstall.sh
    says comet pending 'Remove this unchanged' || { echo "Undo would keep an unchanged plugin." >&2; cat "$tmp/result" >&2; exit 1; }
}
path="$folder/starbay.comet"
apply "${comet[@]}"
# A worktree shares its history with an untouched checkout.
own comet worktree add --quiet --detach "$tmp/worktree"
git -C "$tmp/worktree" commit --quiet --allow-empty -m mine
kept 'another worktree'
[[ $(git -C "$tmp/worktree" log -1 --format=%s) == mine ]]
own comet worktree remove "$tmp/worktree"
theirs
own comet remote set-url origin https://example.com/mine.git
kept 'another origin'
own comet remote set-url origin https://github.com/starbayhq/comet.git
theirs
echo '// mine' >>"$path/Main.qml"
kept 'an edit'
own comet add Main.qml
own comet checkout --quiet HEAD -- .
echo '// mine' >>"$path/Main.qml"
own comet add Main.qml
git -C "$path" show HEAD:Main.qml >"$path/Main.qml"
kept 'a staged edit'
own comet reset --quiet --hard
for flag in assume-unchanged skip-worktree; do
    own comet update-index --"$flag" Main.qml
    echo '// mine' >>"$path/Main.qml"
    [[ -z $(own comet status --porcelain) ]]
    kept "an edit that Git skips with $flag"
    own comet update-index --no-"$flag" Main.qml
    own comet checkout --quiet -- .
done
echo 'my notes' >"$path/CLAUDE.md"
[[ -z $(own comet status --porcelain) ]]
kept 'an ignored file'
rm "$path/CLAUDE.md"
ln -s /etc/hostname "$path/link"
kept 'a link'
rm "$path/link"
chmod -x "$path/bin/comet"
kept 'changed permissions'
chmod +x "$path/bin/comet"
theirs
echo '// mine' >>"$path/Main.qml"
own comet stash --quiet
kept 'a stash'
own comet stash drop --quiet
theirs
own comet commit --quiet --allow-empty -m mine
kept 'a commit'
own comet tag mine
own comet reset --quiet --hard "${plugin_commit[comet]}"
kept 'a commit with just a tag'
own comet tag -d mine >/dev/null
theirs
# No branch shows these, but Git can still bring them back.
own comet checkout --quiet --detach
own comet commit --quiet --allow-empty -m mine
own comet checkout --quiet main
kept 'a commit from a detached HEAD'
theirs
own comet commit --quiet --allow-empty -m mine
own comet reset --quiet --hard "${plugin_commit[comet]}"
kept 'a commit you took back'
theirs
own comet branch mine
kept 'a branch'
own comet branch --quiet -d mine
own comet tag -a mine -m 'my notes'
kept 'a tag with notes'
own comet tag -d mine >/dev/null
kept 'the notes of a deleted tag'
theirs
# An earlier Deck did not record which commits are public.
mv "$state/comet/public" "$tmp/aside"
kept 'a plugin from an earlier Deck' 'an earlier Deck added ~/.config/omarchy/plugins/starbay.comet'
mv "$tmp/aside" "$state/comet/public"
# Its own settings can't run a program or answer for another repository.
own comet config filter.bad.clean "$hostile/program"
own comet config core.fsmonitor "$hostile/program"
own comet config core.worktree "$tmp/comet"
echo '// mine' >>"$path/Main.qml"
kept 'an edit behind a filter and another work tree'
own comet config --unset core.worktree
own comet config --unset core.fsmonitor
own comet config --unset filter.bad.clean
own comet checkout --quiet -- .
# The way to finish must not cost you the edit.
echo '// mine' >>"$path/Main.qml"
omarchy plugin enable starbay.comet
kept 'an edit of a plugin that is on' 'first copy that folder somewhere safe'
omarchy plugin disable starbay.comet
own comet checkout --quiet -- .
theirs
# Someone else's repository in the same place, with its own origin or a borrowed one.
mv "$path" "$tmp/ours"
git clone --quiet "$tmp/comet" "$path"
kept 'another repository'
own comet remote set-url origin https://github.com/starbayhq/comet.git
own comet commit --quiet --allow-empty -m mine
own comet fetch --quiet . HEAD
kept 'a commit that was only fetched from here'
# A fork that now names the official repository still has your commit.
git clone --quiet --bare "$path" "$tmp/fork.git"
rm -rf "$path"
git clone --quiet "$tmp/fork.git" "$path"
own comet remote set-url origin https://github.com/starbayhq/comet.git
kept 'a commit from a fork'
rm -rf "$tmp/fork.git"
rm -rf "$path"
mv "$tmp/ours" "$path"
# A linked folder is outside what Deck looks after.
mv "$folder" "$tmp/plugins"
ln -s "$tmp/plugins" "$folder"
kept 'a linked plugins folder' 'plugins is your own link now'
rm "$folder"
mv "$tmp/plugins" "$folder"
apply ./uninstall.sh
empty "$folder" "$state"
echo "Passed plugins that you changed."

# An update is no change of yours.
apply "${install[@]}"
for name in "${names[@]}"; do
    echo '// newer' >>"$tmp/$name/Main.qml"
    git -C "$tmp/$name" commit --quiet -am newer
    update "$name"
    [[ $(own "$name" rev-parse HEAD) == "$(git -C "$tmp/$name" rev-parse HEAD)" ]]
done
run 0 ./check.sh
assert_report 'all(.actions[]; .status == "present" and .drift.installed != .drift.pinned)'
apply ./uninstall.sh
[[ -z $(ls -A "$folder") && -z $(leftovers) && ! -d $state/comet ]]

# You save an edit, or turn the plugin on, while undo runs.
apply "${comet[@]}"
preview ./uninstall.sh
cat >"$tmp/bin/mv" <<'SH'
#!/bin/bash
if [[ ${!#} == */.deck.*/old && ! -e $HOME/raced ]]; then echo '// mine' >>"$HOME/.config/omarchy/plugins/starbay.comet/Main.qml"; touch "$HOME/raced"; fi
exec /usr/bin/mv "$@"
SH
chmod +x "$tmp/bin/mv"
run 4 ./uninstall.sh --yes --expect-plan "$id"
rm "$tmp/bin/mv" "$HOME/raced"
[[ $(tail -n1 "$path/Main.qml") == '// mine' && -z $(leftovers) ]]
own comet checkout --quiet -- .
preview ./uninstall.sh
cat >"$tmp/bin/mktemp" <<'SH'
#!/bin/bash
if [[ $* == *.deck.* ]]; then touch "$HOME/unexpected"; fi
exec /usr/bin/mktemp "$@"
SH
cat >"$tmp/bin/flock" <<'SH'
#!/bin/bash
echo '{"plugins":[{"id":"starbay.comet"}]}' >"$HOME/.config/omarchy/shell.json"
exec /usr/bin/flock "$@"
SH
chmod +x "$tmp/bin"/{mktemp,flock}
run 4 ./uninstall.sh --yes --expect-plan "$id"
rm "$tmp/bin"/{mktemp,flock}
[[ -d $path ]]
settings '{}'
# Undo has a plan by then. It looks once more while it still holds the plugin.
for change in 'echo "{\"plugins\":[{\"id\":\"starbay.comet\"}]}" >"$HOME/live"' \
    'mkdir "$HOME/.local/bin"; ln -s "$HOME/.config/omarchy/plugins/starbay.comet/bin/comet" "$HOME/.local/bin/comet"' \
    '/usr/bin/mv "$HOME/.config/omarchy/plugins" "$HOME/elsewhere"; ln -s "$HOME/elsewhere" "$HOME/.config/omarchy/plugins"' \
    'unset "${!GIT_@}"; GIT_CONFIG_GLOBAL=/dev/null git -C "$HOME/.config/omarchy/plugins/starbay.comet" worktree add --quiet --detach "$HOME/worktree"'; do
    rm -rf "$HOME/.local/bin"
    preview ./uninstall.sh
    { echo '#!/bin/bash'
      printf 'if [[ ${!#} == */.deck.*/old ]]; then ( %s ) >/dev/null 2>&1; fi\n' "$change"
      echo 'exec /usr/bin/mv "$@"'; } >"$tmp/bin/mv"
    chmod +x "$tmp/bin/mv"
    run 4 ./uninstall.sh --yes --expect-plan "$id"
    rm "$tmp/bin/mv"
    [[ -f $path/manifest.json && -d $state/comet && -z $(leftovers) ]]
    rm -f "$HOME/live"
    if [[ -L $folder ]]; then rm "$folder"; mv "$HOME/elsewhere" "$folder"; fi
    if [[ -d $HOME/worktree ]]; then own comet worktree remove "$HOME/worktree"; fi
done
rm -rf "$HOME/.local/bin"
apply ./uninstall.sh
[[ -z $(ls -A "$folder") ]]
echo "Passed updates and races."

# One that you removed in Omarchy stays away, and doesn't block anything.
apply "${install[@]}"
rm -rf "$folder/starbay.dockside"
apply "${install[@]}"
says dockside preserved 'You removed Dockside'
[[ ! -e $folder/starbay.dockside ]]
apply ./uninstall.sh
[[ -z $(ls -A "$folder") && ! -d $state/dockside ]]

# Your own copy was there first. Deck records nothing and undo can't reach it.
# A development checkout can have any name.
for link in starbay.comet starbay.comet.dev-1; do
    ln -s "$tmp/comet" "$folder/$link"
    apply "${install[@]}"
    says comet preserved 'Keep your own copy'
    apply ./uninstall.sh
    [[ $(ls -A "$folder") == "$link" && -L $folder/$link ]]
    unlink "$folder/$link"
done
echo "Passed plugins of your own."

# Deck remembers which ones you chose, and you can add the others later.
apply "${comet[@]}"
run 0 ./check.sh
assert_report '.selection == "comet"'
./check.sh >"$tmp/out"
grep -Fq './enable.sh comet  Turn on what you want' "$tmp/out"
apply "${install[@]}"
assert_report '[.changes[].key] == ["hatchway","dockside"]'
run 0 ./check.sh
assert_report '.selection == "hatchway,dockside,comet"'
./check.sh >"$tmp/out"
grep -Fq './enable.sh hatchway dockside comet  Turn on what you want' "$tmp/out"
# Without its manifest there is nothing to turn on.
mv "$folder/starbay.comet/manifest.json" "$tmp/aside"
./check.sh >"$tmp/out"
grep -Fq './enable.sh hatchway dockside  Turn on what you want' "$tmp/out"
mv "$tmp/aside" "$folder/starbay.comet/manifest.json"
apply ./uninstall.sh
[[ -z $(ls -A "$folder") ]]
echo "Passed adding plugins later."

# A lost process resumes. Another commit than the reviewed one never arrives.
preview "${install[@]}"
cat >"$tmp/bin/mv" <<'SH'
#!/bin/bash
if [[ ${!#} == */plugins/starbay.dockside ]]; then exit 73; fi
exec /usr/bin/mv "$@"
SH
chmod +x "$tmp/bin/mv"
run 73 "${install[@]}" --yes --expect-plan "$id"
rm "$tmp/bin/mv"
[[ $(ls -A "$folder") == starbay.hatchway && -z $(leftovers) ]]
apply "${install[@]}"
assert_report '[.changes[].key] == ["dockside","comet"]'
# It can also get lost after the plugin arrives but before the record says so.
rm "$state/comet/done"
run 1 ./check.sh
says comet pending 'Finish its recovery record'
# That needs no download.
mv "$tmp/bundles/comet.bundle" "$tmp/aside"
apply "${install[@]}"
assert_report '[.changes[].key] == ["comet"]'
mv "$tmp/aside" "$tmp/bundles/comet.bundle"
update comet
run 0 ./check.sh
apply ./uninstall.sh
sed -i -E 's/^(    \[comet\]=)[0-9a-f]{40}$/\1'"$(printf '0%.0s' {1..40})"'/' lib/plugins.sh
preview "${comet[@]}"
run 3 "${comet[@]}" --yes --expect-plan "$id"
[[ -z $(ls -A "$folder") && -z $(leftovers) ]]
# Nothing was installed, but Deck remembers the choice until you undo it.
apply ./uninstall.sh
assert_report '[.changes[].key] == ["selection"]'
[[ ! -e $state/selection ]]
preview ./uninstall.sh
assert_report '.actions == []'
rm "$tmp/bundles/comet.bundle"
run 2 "${install[@]}" --dry-run
echo "Passed interruptions and the reviewed commit."

# The default follows Deck. Leaving the extras out takes one option.
run 3 ./install.sh --dry-run
assert_report '[.actions[] | select(.key=="systems")][0].status=="pending"'
run 3 ./install.sh --only dawn --dry-run
assert_report '.selection == "dawn" and all(.actions[]; .key != "comet")'
echo "Passed the default selection."
