# Preview an update

Run from a trusted Deck Git checkout. Pass a trusted Flight Kit checkout root. Compare the versions you have verified with commits you already have locally. No fetch, checkout, install, reload or restart runs.

```sh
./tools/update-impact.py --flight-kit "$kit" --deck-ref origin/main --kit-ref origin/main --json
```

Cached remote refs can be stale. Omitted candidate refs default to `HEAD`. Without a saved pair the starting point is each current `HEAD`. A `dirty` checkout has separate local edits. The comparison uses committed inputs only. Inspect working edits separately before switching revisions.

Look at `deck.review` for changed installation inputs and at `kit` for added or removed package requests, option file changes and changed preferences. A removed request never removes an installed app. Inspect all changed files locally with `git diff BEFORE CANDIDATE`. Only mapped settings have live checks. Add `--stow` to recognize `stow/PACKAGE/RELATIVE_HOME_FILE`, `--extra-packages FILE` to compare a separate kit list, or repeat `--setting SOURCE TARGET RELOAD` for a kit file, absolute local destination and short action label.

| State | Review |
| --- | --- |
| `linked`, `link-would-break` | The source controls a live link. Switching revisions can take effect immediately or leave a broken link. |
| `matches-old`, `matches-new` | A regular file has the same bytes as one version. Preview any [copied setting change](copied-config.md) separately. |
| `local-edit`, `other-link`, `missing` | Keep the local edit, other owner or removal. |
| `review`, `unavailable` | Inspect the file locally. |

`override_file` indicates a companion settings file exists. Check whether it overrides the setting. `reloads` suggests apps to check after changing the indicated settings. A copied file stays unchanged until separately updated.

## Record verified revisions

Deck checks the saved selection by default. If your kit follows the full selection, add `--deck-defaults` when recording. This checks `--only all` so an older saved list cannot hide a new default.

After reviewing both installations, use `./tools/update-impact.py --flight-kit "$kit" --record --json`. This requires clean roots and runs this Deck's two base checks. Every action must be present or preserved. Personal choices need their own checks. No candidate scripts are executed. A failed check leaves the previous reference in place. A successful check replaces the local reference for that pair of checkout paths in the [doctor state directory](doctor.md#compare-checks). Keep both commits available locally. Exit 3 indicates an incomplete comparison or blocked verification.
