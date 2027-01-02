# Working on Starbay Deck

## Commit messages

Write every commit as `type(scope): summary`.

- **Type:** `feat`, `fix`, `docs`, `test`, `perf`, `refactor` or `chore`, for the main purpose of the change.
- **Scope:** the subject the change is about, in lowercase and usually one word. Common ones here are `installer`, `flight-kit`, `plugins`, `themes`, `shortcuts`, `doctor`, `recovery`, `release`, `agents` and `website`. Reuse one before adding another. Don't use file names or issue numbers.
- Leave the scope out only when the change covers the whole repo or no single subject fits.
- **Summary:** start with a lowercase imperative verb, such as `add`, `record` or `remove`. Be specific and concise. Keep the case of names and acronyms, and don't end with a period.
- When the reason isn't obvious, explain it in a body after a blank line.

Examples:

- `feat(themes): add Starship Afterglow to the theme picker`
- `fix(flight-kit): accept indented options in the starter`
- `test(plugins): verify that new plugins start turned off`
- `docs(website): document GitHub App access for automatic builds`

## When someone asks for their own Flight Kit

Work in their copy. The public [starter Flight Kit](flight-kit/) is the template. To create a new one, use the requested destination or `$HOME/flight-kit`. Inspect it first, including broken symlinks. For a new destination run `mkdir "$dest" && cp -R flight-kit/. "$dest/"` from Deck. Never merge the template into an existing folder. For an existing Flight Kit follow its own instructions and preserve its layout.

Read the copy's [agent guide](flight-kit/AGENTS.md) and edit only the requested preferences. Keep setup, package installation, activation of Dawn and removal separate from creating a copy. Use the same reviewed JSON interface as a person. Never apply the starter to the owner's running session as a development test.

## When working on an existing desktop

Use the [handbook's task index](docs/handbook.md#where-should-i-start) to find the relevant tool. From a trusted Deck checkout, [`./doctor.sh --json`](docs/doctor.md) checks runtime health. Add `--crashes` for the previous boot or `--agents` to check instruction links. [`./check.sh --json`](docs/installation.md#agents-and-scripts) checks installation separately.

Check [agent prerequisites and restart impact](docs/readiness.md) on demand. Before a heavy job, preview [foreground limits](docs/doctor.md#limit-a-foreground-job) or [temporary jobs](docs/jobs.md) with `--capacity`. Give [GUI tests](docs/isolated-gui.md#limit-a-test) their own limits. Before changing a workstation, review [storage](docs/doctor.md#workspace-storage), [update impact](docs/update-impact.md) or [backup coverage](docs/recovery-archive.md#check-coverage) as appropriate. Keep reports private. Inspection never authorizes changes.

## When changing the website

Read `website/AGENTS.md` and run the checks in `website/README.md` from `website/`. Keep the install examples in sync with Deck’s README. The site builds separately and stays out of the workstation release.

## When changing Deck itself

Deck succeeds when a stranger with a fresh Omarchy workstation can enjoy the setup from public sources alone, then make it their own in a Flight Kit. The [release walkthrough](docs/release.md#the-release-walkthrough) tests that promise. The [curation audit](docs/curation.md) explains the first selection.

- Keep Deck useful to a stranger with only a fresh Omarchy workstation and a public Deck checkout. Flight Kit is optional. Never source private scripts or put personal paths, accounts, credentials or hardware rules in the selection.
- Stock setup selects Dawn and installs Afterglow unselected. The four plugins (Hatchway, Dockside, Comet and Systems), the Systems desktop package and Bash Sunrise start off. Leave activation to the owner. Keep Git plugins pinned in [lib/plugins.sh](lib/plugins.sh) and public archive digests in [lib/archives.sh](lib/archives.sh). Rerun `./tests/plugins.sh --online` after pin changes. Keep removals of existing software, themes and services out of Deck and the starter. An owner can document a separate removal in their personal kit. Undo restores only Deck's recorded changes. Keep the [handbook](docs/handbook.md) in sync with the user experience.
- When a personal Flight Kit exposes a problem with setup, inspection or removal, fix it in Deck if other kits would benefit. Reproduce it with a public test fixture. Keep the personal choice in its own kit.
- Prefer native Omarchy commands, themes and user settings. Check the tested package version before assuming a new override is necessary. Leave upstream files and the owner's running session alone during development.
- Keep configuration fragments small and independently reviewable. Preserve user edits, existing links and conflicting shortcuts. A new application should earn its place in the release walkthrough.
- Run `./tests/curation.sh`, `./tests/plugins.sh`, `./tests/flight-kit.sh`, `./tests/personalization.sh`, `./tests/linked-folders.sh` and `git diff --check` after changing the selection. Report skips. Validate visual changes, installs, updates and recovery in a disposable Omarchy guest before claiming support.
- Keep future installer commands labeled as planned until they work. Separate inspection from mutation, make the same behavior available to people and agents, and verify each applied change.
