#!/usr/bin/env bash
# Commits, links and verification live in a disposable home. Nothing is fetched.
set -euo pipefail
cd -P -- "$(dirname -- "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp" XDG_STATE_HOME="$tmp/state" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=''
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=t@example.org GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=t@example.org
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE
deck=$tmp/deck kit="$tmp/secret kit"
mkdir -p "$deck"/{lib,tools} "$kit"/{mpv,ghostty,stow/test/.config/hypr} "$HOME/.config"/{mpv,ghostty,hypr}
cp tools/update-impact.py "$deck/tools/"
cp lib/{local_git,health_state}.py "$deck/lib/"
cat >"$deck/check.sh" <<'CHECK'
#!/usr/bin/env bash
if [[ ${FAIL:-} && $1 == --flight-kit ]]; then exit 1; fi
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
"${preview[@]}" | jq -e '.baseline=="HEAD" and .kit.dirty==false' >/dev/null
[[ ! -d $XDG_STATE_HOME ]]
"${preview[@]}" --record | jq -e '.status=="recorded"' >/dev/null
echo next >"$deck/lib/plugins.sh"
echo next >"$kit/mpv/deck.conf"
echo next >"$kit/ghostty/deck.conf"
echo next >"$kit/example"
echo ghostty >"$kit/packages.list"
echo ruby >>"$kit/extra.list"
rm "$kit/stow/test/.config/hypr/test.lua"
commit "$kit"
commit "$deck"
FAIL=1 "${preview[@]}" --record >/dev/null && exit 1
"${preview[@]}" >"$tmp/out"
jq -e '.baseline=="verified" and .deck.review==["lib/plugins.sh"] and .kit.packages_added==["ghostty"]
    and .kit.extra_packages.added==["ruby"]
    and .kit.packages_removed==["mpv"] and .reloads==["example","ghostty"]
    and (.kit.settings|map(.state)==["matches-old","linked","local-edit","link-would-break"] and .[1].override_file)' "$tmp/out" >/dev/null
if grep -Fq -e private -e secret -e "$tmp" "$tmp/out"; then exit 1; fi
echo change >"$kit/example"
"${preview[@]}" --record >/dev/null && exit 1
"${preview[@]}" --kit-ref HEAD^ | jq -e '.kit.dirty and .kit.changed_files==0' >/dev/null
"${preview[@]}" --kit-ref unknown >/dev/null && exit 1
for invalid in '{}' '{"revisions":{"deck":"HEAD","kit":"HEAD"}}'; do
    printf '%s\n' "$invalid" >"$XDG_STATE_HOME"/starbay-deck/doctor/verified-*.json
    "${preview[@]}" >"$tmp/out" && exit 1
    jq -e '.status=="blocked"' "$tmp/out" >/dev/null
done
[[ -L $HOME/.config/hypr/test.lua && $(<"$HOME/local") == initial ]]
echo 'Update preview, links, overrides, offline revisions and verified reference passed.'
