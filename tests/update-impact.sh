#!/usr/bin/env bash
# Commits, links and verification live in a disposable home. Nothing is fetched.
set -euo pipefail
cd -P -- "$(dirname -- "$0")/.."
source tests/tool.bash
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=t@example.org GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=t@example.org
deck=$tmp/deck kit="$tmp/secret kit"
mkdir -p "$deck"/{lib,tools} "$kit"/{mpv,ghostty,stow/test/.config/hypr} "$HOME/.config"/{mpv,ghostty,hypr}
cp tools/update-impact.py "$deck/tools/"
cp lib/{local_git,health_state}.py "$deck/lib/"
cat >"$deck/check.sh" <<'CHECK'
#!/usr/bin/env bash
if [[ ${FAIL:-} && $1 == --flight-kit ]]; then exit 1; fi
if [[ $1 == --only && $2 == all ]]; then exit 1; fi
echo '{"ready":true,"actions":[{"status":"preserved"}]}'
CHECK
chmod +x "$deck/check.sh"
echo old >"$deck/lib/plugins.sh"
echo mpv >"$kit/packages.list"
echo python >"$kit/extra.list"
echo first >"$kit/mpv/deck.conf"
echo before >"$kit/ghostty/deck.conf"
echo old >"$kit/stow/test/.config/hypr/test.lua"
echo initial >"$kit/example"
echo private >"$HOME/.config/mpv/deck.conf"
echo private >"$HOME/.config/ghostty/config.user"
cp "$kit/example" "$HOME/local"
ln -s "$kit/ghostty/deck.conf" "$HOME/.config/ghostty/deck.conf"
ln -s "$kit/stow/test/.config/hypr/test.lua" "$HOME/.config/hypr/test.lua"
commit() { git -C "$1" add .; git -C "$1" commit -qm trial; }
for root in "$kit" "$deck"; do
    git init -q "$root"
    commit "$root"
done
preview=("$deck/tools/update-impact.py" --flight-kit "$kit" --stow --extra-packages extra.list --setting example "$HOME/local" example --json)
"${preview[@]}" | jq -e '.baseline=="HEAD" and .kit.dirty==false and .kit.changed_files==0
    and .kit.packages_added==[] and .kit.extra_packages=={"added":[],"removed":[]}' >/dev/null
[[ ! -d $XDG_STATE_HOME ]]
"${preview[@]}" --record | jq -e '.status=="recorded"' >/dev/null
echo next >"$deck/lib/plugins.sh"
echo new >"$deck/lib/packages.sh"
echo unrelated >"$deck/lib/notes.md"
echo next >"$kit/mpv/deck.conf"
echo next >"$kit/ghostty/deck.conf"
echo next >"$kit/example"
echo ghostty >"$kit/packages.list"
echo ruby >>"$kit/extra.list"
rm "$kit/stow/test/.config/hypr/test.lua"
commit "$kit"
commit "$deck"
FAIL=1 capture 3 "${preview[@]}" --record
capture 3 "${preview[@]}" --record --deck-defaults
capture 0 "${preview[@]}"
jq -e '.baseline=="verified" and .deck.review==["lib/packages.sh","lib/plugins.sh"] and .kit.packages_added==["ghostty"]
    and .kit.extra_packages.added==["ruby"]
    and .kit.packages_removed==["mpv"] and .reloads==["example","ghostty"]
    and (.kit.settings|map(.state)==["matches-old","linked","local-edit","link-would-break"] and .[1].override_file)' "$report" >/dev/null
if grep -Fq -e private -e secret "$report"; then exit 1; fi
echo change >"$kit/example"
capture 3 "${preview[@]}" --record
"${preview[@]}" --kit-ref HEAD^ | jq -e '.kit.dirty and .kit.changed_files==0' >/dev/null
capture 3 "${preview[@]}" --kit-ref unknown
# Like the other checkout inspections, reject a linked .git directory.
mv "$kit/.git" "$tmp/metadata"
ln -s "$tmp/metadata" "$kit/.git"
capture 3 "${preview[@]}"
rm "$kit/.git"
mv "$tmp/metadata" "$kit/.git"
rm "$kit/extra.list"
commit "$kit"
"${preview[@]}" | jq -e '.kit.extra_packages=={"added":[],"removed":["python"]}' >/dev/null
for invalid in '{}' '{"revisions":{"deck":"HEAD","kit":"HEAD"}}'; do
    printf '%s\n' "$invalid" >"$XDG_STATE_HOME"/starbay-deck/doctor/verified-*.json
    capture 3 "${preview[@]}"
    jq -e '.status=="blocked"' "$report" >/dev/null
done
[[ -L $HOME/.config/hypr/test.lua && $(<"$HOME/local") == initial ]]
echo 'Update preview, links, overrides, offline revisions and verified reference passed.'
