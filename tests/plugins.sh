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
state="$HOME/.local/state/starbay-deck"
mkdir -p "$folder"
echo '{"plugins":[]}' >"$shell"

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
    'plugin enable '*) change --arg id "$3" '.plugins += [{id:$id}]' ;;
    'plugin disable '*) change --arg id "$3" '.plugins -= [{id:$id}]' ;;
    *) exit 1 ;;
esac
SH
printf '#!/bin/bash\necho "$*" >>"$HOME/rescans"\n' >"$tmp/bin/omarchy-shell"
printf '#!/bin/bash\n[[ $* == -Qq ]]\n' >"$tmp/bin/pacman"
chmod +x "$tmp/bin"/*
if ! command -v omarchy-plugin-validate >/dev/null; then
    printf '#!/bin/bash\njq -e .id "$1/manifest.json" >/dev/null\n' >"$tmp/bin/omarchy-plugin-validate"
    chmod +x "$tmp/bin/omarchy-plugin-validate"
fi
export PATH="$tmp/bin:$PATH"

all_off() { [[ $(jq '.plugins | length' "$shell") == 0 ]]; }
leftovers() { find "$HOME/.config/omarchy" -maxdepth 2 -name '.deck.*' -print -quit; }

if (( online )); then
    apply ./install.sh --only hatchway,dockside,comet
    assert_report '.applied and ([.changes[].key] == ["hatchway","dockside","comet"])'
    for name in "${names[@]}"; do
        path="$folder/starbay.$name"
        [[ $(git -C "$path" remote get-url origin) == "https://github.com/starbayhq/$name.git" ]]
        git -C "$path" merge-base --is-ancestor HEAD origin/main
    done
    all_off
    run 0 ./check.sh
    apply ./uninstall.sh
    [[ -z $(ls -A "$folder") ]]
    echo "The three published plugins installed turned off, passed the check and were removed."
    exit 0
fi

# Run a copy of Deck whose reviewed commits are those of the stand-ins.
deck="$tmp/deck"
mkdir "$deck" "$tmp/bundles"
cp -R -- *.sh lib config flight-kit themes "$deck/"
for name in "${names[@]}"; do
    repo="$tmp/$name"
    git init --quiet --initial-branch=main "$repo"
    mkdir "$repo/bin"
    jq -n --arg id "starbay.$name" '{schemaVersion:1,id:$id,name:$id,version:"1",kinds:["service"],entryPoints:{service:"Main.qml"}}' >"$repo/manifest.json"
    echo 'Item {}' >"$repo/Main.qml"
    cat >"$repo/bin/$name" <<'SH'
#!/bin/bash
name=${0##*/}
echo "$name $*" >>"$HOME/setup"
if [[ -e $HOME/fail-$name-$1 ]]; then exit 1; fi
if [[ $1 == install ]]; then omarchy plugin enable "starbay.$name"; fi
if [[ $* == "call system.info" ]]; then echo '{"data":{"ready":true}}'; fi
SH
    chmod +x "$repo/bin/$name"
    git -C "$repo" add -A
    git -C "$repo" commit --quiet -m first
    git -C "$repo" bundle create --quiet "$tmp/bundles/$name.bundle" main
    sed -i -E "s/^(    \[$name\]=)[0-9a-f]{40}$/\1$(git -C "$repo" rev-parse HEAD)/" "$deck/lib/plugins.sh"
done
cd "$deck"
install=(./install.sh --only hatchway,dockside,comet --archives "$tmp/bundles")

# Turned off, complete, and ready for Omarchy's own update command.
apply "${install[@]}"
assert_report '[.changes[].key] == ["hatchway","dockside","comet"]'
all_off
for name in "${names[@]}"; do
    [[ $(git -C "$folder/starbay.$name" remote get-url origin) == "https://github.com/starbayhq/$name.git" ]]
done
[[ -z $(leftovers) && -s $HOME/rescans ]]
run 0 ./check.sh
assert_report 'all(.actions[]; .status == "present")'
preview "${install[@]}"
assert_report '[.actions[].status] | unique == ["present"]'
echo "Passed turned off by default."

# Nobody turns on a plugin by accident, and one problem doesn't stop the rest.
enable() { local want=$1 rc=0; shift; ./enable.sh "$@" >"$tmp/out" 2>&1 </dev/null || rc=$?; [[ $rc == "$want" ]] || { cat "$tmp/out" >&2; exit 1; }; }
enable 2 all
enable 2 unknown
enable 0
grep -Eq 'Hatchway +off' "$tmp/out"
all_off
[[ ! -e $HOME/setup ]]
enable 0 comet --yes
[[ $(<"$HOME/setup") == 'comet install' && $(jq -c .plugins "$shell") == '[{"id":"starbay.comet"}]' ]]
touch "$HOME/fail-hatchway-setup"
enable 3 all --yes
grep -Fq "Needs a look: Hatchway's key" "$tmp/out"
grep -Fxq 'hatchway setup hyprland --yes' "$HOME/setup"
[[ $(jq '.plugins | length' "$shell") == 3 ]]
omarchy plugin disable starbay.hatchway
rm "$HOME/fail-hatchway-setup"
touch "$HOME/fail-hatchway-call"
enable 3 hatchway --yes
grep -Fq 'Run omarchy restart shell.' "$tmp/out"
omarchy plugin disable starbay.hatchway
rm "$HOME/fail-hatchway-call"
enable 0 hatchway --yes
enable 0 all --yes
[[ $(grep -c 'already on' "$tmp/out") == 3 ]]
run 0 ./check.sh
echo "Passed turning them on."

# Undo leaves what is in use, and says how to finish.
apply ./uninstall.sh
assert_report '[.actions[].status] == ["preserved","preserved","preserved"] and all(.actions[]; .effect | contains("turned on"))'
for name in "${names[@]}"; do omarchy plugin disable "starbay.$name"; done

# Your edit, commit or stash makes a checkout yours. An update doesn't.
own() { git -C "$folder/starbay.$1" "${@:2}"; }
echo '// mine' >>"$folder/starbay.hatchway/Main.qml"
echo '// mine' >>"$folder/starbay.dockside/Main.qml"
own dockside commit --quiet -am mine
echo '// mine' >>"$folder/starbay.comet/Main.qml"
own comet stash --quiet
apply ./uninstall.sh
assert_report '[.actions[].status] == ["preserved","preserved","preserved"]'
own hatchway checkout --quiet Main.qml
own dockside reset --quiet --hard origin/main
own comet stash drop --quiet
for name in "${names[@]}"; do
    echo '// newer' >>"$tmp/$name/Main.qml"
    git -C "$tmp/$name" commit --quiet -am newer
    own "$name" fetch --quiet "$tmp/$name" HEAD
    own "$name" merge --quiet --ff-only FETCH_HEAD
done
run 0 ./check.sh
assert_report 'all(.actions[]; .status == "present")'
apply ./uninstall.sh
[[ -z $(ls -A "$folder") && -z $(leftovers) && ! -d $state/comet ]]
echo "Passed undo."

# One that you removed in Omarchy stays away, and doesn't block anything.
apply "${install[@]}"
rm -rf "$folder/starbay.dockside"
apply "${install[@]}"
assert_report 'any(.actions[]; .key == "dockside" and .status == "preserved")'
[[ ! -e $folder/starbay.dockside ]]
apply ./uninstall.sh
[[ -z $(ls -A "$folder") && ! -d $state/dockside ]]

# Your own copy was there first. Deck records nothing and undo can't reach it.
ln -s "$tmp/comet" "$folder/starbay.comet"
apply "${install[@]}"
assert_report 'any(.actions[]; .key == "comet" and .status == "preserved")'
apply ./uninstall.sh
[[ $(ls -A "$folder") == starbay.comet && -L $folder/starbay.comet ]]
unlink "$folder/starbay.comet"
echo "Passed plugins of your own."

# Deck remembers which ones you chose, and you can add the others later.
apply ./install.sh --only comet --archives "$tmp/bundles"
run 0 ./check.sh
assert_report '.selection == "comet"'
apply "${install[@]}"
assert_report '[.changes[].key] == ["hatchway","dockside"]'
run 0 ./check.sh
assert_report '.selection == "hatchway,dockside,comet"'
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
apply ./uninstall.sh
sed -i -E 's/^(    \[comet\]=)[0-9a-f]{40}$/\1'"$(printf '0%.0s' {1..40})"'/' lib/plugins.sh
preview "${install[@]}"
run 3 "${install[@]}" --yes --expect-plan "$id"
[[ ! -e $folder/starbay.comet && -z $(leftovers) ]]
rm "$tmp/bundles/comet.bundle"
run 2 "${install[@]}" --dry-run
apply ./uninstall.sh
[[ -z $(ls -A "$folder") ]]
echo "Passed interruptions and the reviewed commit."

# The default is all four. Leaving the plugins out takes one option.
run 3 ./install.sh --dry-run
assert_report '.selection == "dawn,hatchway,dockside,comet"'
run 3 ./install.sh --only dawn --dry-run
assert_report '.selection == "dawn" and all(.actions[]; .key != "comet")'
echo "Passed the default selection."
