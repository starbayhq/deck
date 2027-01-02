# Deck handbook

**Install Deck. Make it yours with a Flight Kit.**

## What does a fresh install change?

Deck selects Starship Dawn with its three illustrations and three wallpapers from Omarchy’s collection. It puts Afterglow in the picker and leaves [Hatchway, Dockside, Comet and Systems](installation.md#the-four-plugins), the desktop app and Bash Sunrise turned off. Existing themes stay in the picker. Your terminal, editor, apps, shortcuts and services stay yours. Switching themes changes the wallpaper and app colors and runs Omarchy's existing theme hooks.

From a trusted Deck checkout on the [tested Omarchy version](v0.1.md), start with `./install.sh --dry-run`. Expect two themes, four plugins, the Systems desktop package, the Bash greeting and the switch to Dawn. Read the [installation guide](installation.md) before applying. Use **Super+Ctrl+T** to switch back to a favorite at any time.

## Where should I start?

| I want to… | Open |
| --- | --- |
| See Dawn before switching | [Preview the theme](appearance.md#try-the-colors-without-changing-your-session) |
| Start a terminal with Dawn’s sunrise on my own background | [Preview, enable or update the Bash greeting](appearance.md#show-the-sunrise-in-bash) |
| Turn on Systems in the bar or app launcher | [Enable each independently](installation.md#systems-desktop) |
| Turn on the launcher, dock and cursor | [Turn on the plugins](../README.md#turn-on-the-plugins) |
| Add another theme and keep my current one active | [Add a theme without switching](appearance.md#add-a-theme-without-switching) |
| Try the apps and shortcuts in the screenshots | [Copy the starter Flight Kit](../flight-kit/README.md) |
| Try just mpv or keep my launchers and volume keys | [Choose what to keep](../flight-kit/README.md#keep-what-fits) before the first preview |
| Add developer tools on just one machine | [Try the starter’s optional list](../flight-kit/README.md#optional-developer-tools) or [make your own](installation.md#install-a-separate-package-list) |
| Find out why a workstation feels slow | [Check memory, storage and the desktop](doctor.md) or [limit a foreground job](doctor.md#limit-a-foreground-job) |
| Check what changed after maintenance | [Compare checks](doctor.md#compare-checks) and [track unfinished work](doctor.md#maintenance-history) |
| See what an update might affect | [Preview local commits against live settings](update-impact.md) |
| Check the previous boot | [Look for crash indicators](doctor.md#crashes-after-reboot) |
| Find what a reboot would interrupt | [Check the kernel, managed jobs and outstanding maintenance](readiness.md#before-a-restart) |
| Check skills, runtimes and GUI prerequisites | [Inspect the agent environment](readiness.md#before-an-agent-task) and add `--versions` to compare runtimes |
| Leave a test or preview running with a deadline | [Manage a background job](jobs.md) and [verify its result or HTTP listener](jobs.md#inspect-and-stop) |
| Investigate a large worktree or cache | [Measure storage and check file sharing](doctor.md#workspace-storage) |
| Check an agent’s instructions and tools | [Inspect links](doctor.md#agent-instructions) and [compare PATHs](doctor.md#missing-tools) |
| Keep test windows and build files separate | [Use a private display or browser](isolated-gui.md) and [temporary disk space](doctor.md#disk-backed-scratch-space) |
| Keep a screenshot of a failing test | [Capture only the disposable browser or test display](isolated-gui.md#keep-a-screenshot) |
| Rehearse setup and undo without changing this PC | [Test one setting or a full Flight Kit in a guest](rehearse-vm.md) |
| Review a copied configuration update | [Compare both templates with the installed copy](copied-config.md) |
| Check for private data before sharing | [Scan tracked or staged files](private-check.md) |
| Inspect a project before running it | Run [`./tools/project.sh --json DIRECTORY`](../tools/project.sh) to check Ruby, Node, Go and mise filenames. Add `--dependencies` to compare the last document of `pnpm-lock.yaml` with `node_modules/.pnpm/lock.yaml`. Links, empty project locks and files over 16 MiB need review. Exit 3 lists issues. A match cannot prove installation finished. |
| Change the font size, editor or player | [Find the file to edit](../config/README.md) |
| Keep my dotfiles and try one part | [Pick the look, the apps or one app](../README.md#keep-your-dotfiles) |
| Keep my Bash files, links and overrides | [Bring existing settings](personalization.md) |
| Save work I haven't pushed | [Check for local Git work](git-work.md) and [back up commits and tracked edits](personalization.md#keep-local-git-work) |
| Keep a verified copy of both sources | [Create and test a recovery archive](recovery-archive.md) |
| Check snapshots and the latest archive | [Inspect coverage and verify the backup destination](recovery-archive.md#check-coverage) |
| Move to a new computer | [Save what the kit doesn't hold, then set it up again](personalization.md#move-to-a-new-computer) |
| Ask an agent to set up my copy | [Review the same plan in JSON](installation.md#agents-and-scripts) |
| See what Deck owns | Run `./check.sh` for the theme and plugins or `./check.sh --flight-kit "$HOME/flight-kit"` for your copy. |

When restoring a copy, check `packages.missing` in the [JSON report](installation.md#agents-and-scripts) before installing anything. If you see `other-kit`, inspect the kit already linked on that machine. Keep the original path and recovery files intact.

## Where can I keep notes?

[Logbook](https://logbook.starbayhq.com/) is a notebook you run yourself, for all your devices. It keeps your notes as Markdown files and opens with one key. [Add it after setup](../config/README.md#keep-notes-on-one-key). Deck doesn't install it, because you choose where it runs.

Moving machines? Back up the folder Logbook serves, or any other notes folder, and [restore it into a new one](personalization.md#restore-a-private-folder).

## Can I edit these files after setup?

Yes. Add a shortcut to `bindings.lua`, a line to `mpv.conf` or pick another theme. The kit keeps working and you can still add packages. A check marks a file you took over as `preserved`.

## What if I want less?

**Skip the plugins.** Run `./install.sh --only dawn`. If you have them already, leave them off. They do nothing until you turn them on.

**Skip an app.** Leave it out of your copy's `packages.list` before setup. Deleting a line later leaves installed software in place.

**Undo a Deck change.** [Preview recovery](installation.md#interruptions-and-removal) for Deck or your Flight Kit. Undo uses the record of what Deck changed. It takes out Deck's own lines and keeps installed packages, personal files and later edits. A plugin that you turned on or changed stays too, and the preview says how to finish.

**Remove something I already had.** Document that choice in your own Flight Kit. Check what depends on it, use the appropriate Omarchy command separately and verify the result. Stock Deck and the starter have no removal list. Deck never executes scripts from your kit.
