#!/usr/bin/env bash
# Exercise a real local Git clone. No session, saved Git config or network.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/my home" PATH="$tmp/bin:/usr/bin" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
unset XDG_CONFIG_HOME GIT_DIR GIT_WORK_TREE
themes=$HOME/.config/omarchy/themes
repo="$tmp/omarchy-night-sky-theme"
mkdir -p "$HOME" "$tmp/bin" "$repo/backgrounds"
cat >"$tmp/bin/omarchy" <<'SH'
#!/bin/bash
[[ $* == 'theme list --folders' ]] || { touch "$HOME/unexpected"; exit 1; }
echo stock
for t in "$HOME"/.config/omarchy/themes/*; do
    if [[ -d $t ]]; then echo "${t##*/}"; fi
done
SH
cat >"$tmp/bin/omarchy-theme-switcher" <<'SH'
#!/bin/bash
set -eu
[[ $* == --print-rows && $XDG_CACHE_HOME == "$HOME/.cache" && $HOME == */.deck-theme.* ]]
theme=$HOME/.config/omarchy/themes/night-sky
[[ -d $theme ]]
cover="$theme/preview.png"
if [[ ! -f $cover ]]; then cover="$theme/backgrounds/a moon.WEBP"; fi
ln -s "$cover" "$HOME/night-sky.png"
printf '%s\t%s\n' "$HOME/night-sky.png" "$HOME/night-sky.png"
SH
chmod +x "$tmp/bin/omarchy" "$tmp/bin/omarchy-theme-switcher"
run() {
    local expected=$1 status=$2 rc=0
    shift 2
    ./themes/add.sh --json "$@" >"$tmp/out" 2>"$tmp/log" || rc=$?
    [[ $rc == "$expected" && ! -e $HOME/unexpected ]] || { cat "$tmp/out" "$tmp/log"; exit 1; }
    if [[ $rc != 2 ]]; then
        jq -e --arg status "$status" --argjson code "$rc" \
            '.status==$status and .ready==($code==0)' "$tmp/out" >/dev/null
    fi
}

for invalid in 'https://user:secret@example.org/theme' 'https://site/..' 'ext::sh' 'git@site:theme' 'https://site/theme?private'; do
    run 2 invalid "$invalid"
done
run 2 invalid --undo --apply https://example.org/omarchy-night-sky-theme.git
run 3 conflict https://example.org/omarchy-stock-theme.git
run 0 pending https://example.org/omarchy-night-sky-theme.git
jq -e '.name=="night-sky"' "$tmp/out" >/dev/null
git init -q "$repo"
echo image >"$repo/backgrounds/demo.png"
commit() {
    git -C "$repo" add .
    git -C "$repo" -c user.name=Test -c user.email=fixture@example.org commit --no-gpg-sign -qm fixture
}
commit
run 0 pending "$repo"
[[ ! -e $HOME/.config ]]
run 3 failed --apply "$repo"
[[ ! -e $themes/night-sky && -z $(find "$HOME" -name '.deck-theme.*' -print -quit) ]]
echo colors >"$repo/colors.toml"
mv "$repo/backgrounds/demo.png" "$repo/backgrounds/README"
touch "$repo/backgrounds/empty.jpg"
ln -s README "$repo/backgrounds/link.jpg"
mkdir "$repo/backgrounds/nested"
echo image >"$repo/backgrounds/nested/file.png"
commit
run 3 failed --apply "$repo"
[[ ! -e $themes/night-sky ]]
echo image >"$repo/backgrounds/a moon.WEBP"
touch "$repo/preview.png"
commit
run 3 failed --apply "$repo"
[[ ! -e $themes/night-sky ]]
rm "$repo/preview.png"
commit
echo private >"$repo/local"
run 0 added --apply "$repo"
[[ -d $themes/night-sky/.git && ! -L $themes/night-sky && ! -e $themes/night-sky/local ]]
echo edited >"$themes/night-sky/colors.toml"
run 0 preserved --apply "$repo"
[[ $(<"$themes/night-sky/colors.toml") == edited ]]
rm "$themes/night-sky/backgrounds/a moon.WEBP"
run 3 conflict --apply "$repo"
[[ $(<"$themes/night-sky/colors.toml") == edited ]]
echo video >"$themes/night-sky/backgrounds/sky.webm"
run 0 preserved "$repo"
mv "$themes/night-sky" "$tmp/old"
# A destination can appear after preview or during a slow clone.
cat >"$tmp/bin/git" <<'SH'
#!/bin/bash
mkdir "$HOME/.config/omarchy/themes/night-sky"
exec /usr/bin/git "$@"
SH
chmod +x "$tmp/bin/git"
run 3 conflict --apply "$repo"
rmdir "$themes/night-sky"
rm "$tmp/bin/git"
ln -s "$tmp/old" "$themes/night-sky"
run 0 preserved --apply "$repo"
mv "$tmp/old" "$tmp/moved"
run 3 conflict --apply "$repo"
[[ -L $themes/night-sky ]]
mv "$themes" "$tmp/linked"
ln -s "$tmp/linked" "$themes"
run 3 conflict --apply "$repo"
echo "Extra themes, local changes, missing assets and linked destinations passed."
