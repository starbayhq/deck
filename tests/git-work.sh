#!/usr/bin/env bash
# Synthetic repositories and cached refs only. No remote operations or personal Git settings.
set -euo pipefail
cd -P -- "$(dirname "$0")/.."
tool="$PWD/tools/git-work.py"
source tests/tool.bash
repo="$tmp/private project"
reject=(-e private -e sentinel)
check() { capture "$1" "$tool" "${@:2}"; }
check 2 --json
check 2 --sentinel
git init -q -b main "$repo"
cd "$repo"
git config user.name Tester
git config user.email tester@example.org
check 1 --json .
jq -e '.cached_refs and .checkouts[0].unborn' "$report" >/dev/null
echo start >"sentinel filename"
git add .
git commit -qm sentinel
# Manufacture a tracking branch locally, without ever contacting an origin.
git remote add origin "$tmp/sentinel"
git update-ref refs/remotes/origin/main HEAD
git branch --set-upstream-to=origin/main >/dev/null
check 0 --json "$repo"
jq -e '.status=="ok" and .checkouts[0].local_commits==0' "$report" >/dev/null
# A deleted gitlink is staged work even when no submodule remains in the index.
git update-index --add --cacheinfo "160000,$(git rev-parse HEAD),sentinel-module"
git commit -qm sentinel
git update-ref refs/remotes/origin/main HEAD
git update-index --force-remove sentinel-module
check 1 --json .
jq -e '.checkouts[0] | .staged==1 and .submodule_entries==0 and .local_commits==0' "$report" >/dev/null
git commit -qm sentinel
git update-ref refs/remotes/origin/main HEAD
mkdir inside
ln -s "$repo" "$tmp/alias"
check 3 --json . inside "$tmp/alias" "$tmp/missing"
jq -e '.status=="partial" and [.checkouts[].status]==["ok","partial","partial","partial"]' "$report" >/dev/null

echo changed >>"sentinel filename"
git stash push -qm sentinel
echo committed >>"sentinel filename"
git commit -qam sentinel
git branch sentinel
git branch --track gone origin/main >/dev/null
git config branch.gone.merge refs/heads/missing
echo staged >>"sentinel filename"
git add .
echo unstaged >>"sentinel filename"
touch $'sentinel\nsecond line'
# Ignore ambient repo selection, file monitors and optional index writes.
printf '#!/bin/sh\ntouch "%s/unexpected"\n' "$tmp" >"$tmp/monitor"
chmod +x "$tmp/monitor"
git config core.fsmonitor "$tmp/monitor"
before=$(stat -c '%i %y' .git/index)
GIT_DIR="$tmp/missing" GIT_INDEX_FILE="$tmp/missing" GIT_WORK_TREE="$tmp/missing" check 1 --json .
jq -e '.status=="review" and (.checkouts[0] |
    .staged==1 and .unstaged==1 and .untracked==1 and .stashes==1 and
    .branches_ahead==1 and .no_upstream==1 and .missing_upstream==1 and .local_commits==1)' "$report" >/dev/null
check 1 .
grep -q 'Checkout 1  review' "$report"
[[ $(stat -c '%i %y' .git/index) == "$before" ]]
git config --unset core.fsmonitor
git config filter.sentinel.clean "$tmp/monitor"
echo '* filter=sentinel' >.gitattributes
check 3 --json .
jq -e '.checkouts[0].reason|contains("filters")' "$report" >/dev/null
git config --unset filter.sentinel.clean
rm .gitattributes

# A commit on a different cached branch can still be ahead of its own upstream.
git update-ref refs/remotes/origin/other HEAD
check 1 --json .
jq -e '.checkouts[0] | .local_commits==0 and .branches_ahead==1' "$report" >/dev/null
git update-ref -d refs/remotes/origin/other

# Detached commits and dirt in a linked worktree need a separate look.
other="$tmp/private worktree"
git worktree add -q --detach "$other" HEAD
git -C "$other" commit --allow-empty -qm sentinel
touch "$other/sentinel"
check 1 --json .
jq -e '.checkouts[0].unselected_worktrees==1' "$report" >/dev/null
check 1 --json . "$other"
jq -e 'all(.checkouts[]; .unselected_worktrees==0) and
    (.checkouts[1] | .detached and .local_commits==2 and .untracked==1 and .staged==0)' "$report" >/dev/null

# Conflicts are their own category. Never recurse into a submodule checkout.
blob=$(git rev-parse 'HEAD:sentinel filename')
printf '100644 %s 2\tconflict\n100644 %s 3\tconflict\n' "$blob" "$blob" | git update-index --index-info
git init -q -b main submodule
git -C submodule -c user.name=T -c user.email=t@example.org commit --allow-empty -qm sentinel
touch submodule/sentinel
git update-index --add --cacheinfo "160000,$(git -C submodule rev-parse HEAD),submodule"
check 1 --json .
jq -e '.checkouts[0] | .conflicts==1 and .submodule_entries==1 and .staged==2 and .unstaged==1' "$report" >/dev/null

# A shallow boundary makes history incomplete, even if status is otherwise clean.
git rev-parse HEAD >.git/shallow
check 3 --json .
jq -e '.checkouts[0] | .status=="partial" and .stashes==1' "$report" >/dev/null
echo 'Local Git inventory, branch and worktree counts, privacy and partial results passed.'
