# Find local Git work before a rebuild

Run this from Deck for each **trusted checkout root** you want to inspect. For example, check Deck and a Flight Kit together.

```sh
./tools/git-work.py . "$HOME/flight-kit"
./tools/git-work.py --json . "$HOME/flight-kit"
```

The report numbers checkouts in argument order and omits repository names, paths, branch names, commit IDs and file contents. The tool uses local Git data only. It leaves the index and working files alone, disables hooks and the file monitor, and never fetches or pushes. **Cached remote branches can be stale.** Even a clear result cannot confirm what is on the server.

| Exit | Status | Meaning |
| --- | --- | --- |
| 0 | `ok` | No local work showed up in the selected checks. |
| 1 | `review` | Inspect the reported items before moving or erasing anything. |
| 2 | Usage | Supply at least one checkout root. |
| 3 | `partial` | Review incomplete rows and any findings in the other rows. Use real checkout roots without directory links. Shallow history, local clean or process filters, missing objects, Git warnings or a timeout can prevent a complete result. |

## Read the counts

- `local_commits` counts unique commits reachable from local branches or the selected HEAD that no cached remote branch contains. `branches_ahead` counts branches with commits missing from their own upstream, even if another remote branch contains them. Check `no_upstream` and `missing_upstream` for branches without remote tracking or whose tracking ref is gone.
- `staged`, `unstaged`, `untracked` and `conflicts` count paths. A partially staged file appears twice. Renames count as a deletion and addition. `unborn` means the current branch has no commit. `detached` means HEAD is outside a branch.
- `stashes` counts saved stashes. `unselected_worktrees` flags other registered working trees. Include each trusted root explicitly to check its files and HEAD. Branch and stash counts repeat across linked worktrees, so avoid adding them together.
- `submodule_entries` flags Git links in the index. Check each trusted submodule separately. Ignored files, tags, reflog-only commits and Git LFS content need separate review.

For a finding, inspect `git status`, `git branch -vv`, `git stash list` and `git worktree list` privately in that checkout. Follow [Keep local Git work](personalization.md#keep-local-git-work) for the current commit and tracked edits. Save untracked files, other branches and stashes separately.
