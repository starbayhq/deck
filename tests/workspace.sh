#!/usr/bin/env bash
set -euo pipefail
cd -P -- "$(dirname "$0")/.."
source tests/tool.bash
repo="$tmp/secret-repo"
git init -q "$repo"
git -C "$repo" -c user.name=T -c user.email=t@example.org commit --allow-empty -qm test
git -C "$repo" worktree add --quiet --detach "$tmp/linked"
mkdir "$tmp/cache"
pack=$repo/.git/objects/pack
echo x >"$pack/tmp_pack_old"
touch -d '2 days ago' "$pack/tmp_pack_old"
echo fresh >"$pack/tmp_pack_new"
ln -s "$pack/tmp_pack_old" "$pack/tmp_pack_bad"
args=(--cache "$tmp/cache" --json "$repo" "$tmp/linked")
capture 1 ./tools/workspace.py --save-cache --probe-links "${args[@]}"
[[ -z $(ls -A "$tmp/cache") && -z $(git -C "$repo" status --porcelain) ]]
jq -e '.checks | .cache.saved and (.["checkout-1"]|.temporary_packs==2 and .older_than_day==1 and .older_bytes==2 and .hardlink)
   and .["checkout-2"].shared_object_store and .limits.watches>0' "$report" >/dev/null
mkdir "$tmp/cache"/{go-build,secret}
head -c 65536 /dev/urandom >"$tmp/cache/go-build/example"
echo private >"$tmp/cache/secret/file"
ln -s "$repo" "$tmp/shortcut"
capture 3 ./tools/workspace.py --cache-details "${args[@]}" "$tmp/shortcut" "$tmp/bad"
[[ -f $pack/tmp_pack_old && -L $pack/tmp_pack_bad ]]
jq -e '.checks["checkout-3"].status=="partial" and .checks["checkout-1"].status=="review" and
    (.checks.cache | .baseline and .categories["go-build"].growth_bytes>0 and .free_bytes>0
        and .growth_bytes==([.categories[].growth_bytes]|add))' "$report" >/dev/null
if grep -rEq 'secret|tmp_pack_|/tmp/' "$report" "$tmp/state"; then exit 1; fi
echo 'Worktree sharing, old Git packs, partial reports and disposable probes passed.'
