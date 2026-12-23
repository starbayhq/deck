# Deck handbook

**Install Deck. Make it yours with a Flight Kit.**

## What does a fresh install change?

Deck adds Starship Dawn, prepares six wallpapers from Omarchy's own collection and selects the theme. Existing themes stay in the picker. Your terminal, editor, apps, shortcuts and services stay yours. Switching themes changes the wallpaper and app colors and runs Omarchy's existing theme hooks.

From a trusted Deck checkout on the [tested Omarchy version](v0.1.md), start with `./install.sh --dry-run`. Expect only the Dawn files and theme switch. Read the [installation guide](installation.md) before applying. Use **Super+Ctrl+T** to switch back to a favorite at any time.

## Where should I start?

| I want to… | Open |
| --- | --- |
| See Dawn before switching | [Preview the theme](appearance.md#try-the-colors-without-changing-your-session) |
| Add another theme and keep my current one active | [Add a theme without switching](appearance.md#add-a-theme-without-switching) |
| Try the apps and shortcuts in the screenshots | [Copy the starter Flight Kit](../flight-kit/README.md) |
| Install a list of tools without changing my setup | [Use a separate package list](installation.md#install-a-separate-package-list) |
| Inspect a project before running it | Run [`./tools/project.sh --json DIRECTORY`](../tools/project.sh) to check Ruby, Node, Go and mise filenames. It reads no project code and runs no installers. Exit 3 means review the reported issues. |
| Change the font size, editor or player | [Find the file to edit](../config/README.md) |
| Keep my Bash files, links and overrides | [Bring existing settings](personalization.md) |
| Save work I haven't pushed | [Keep a private Git backup](personalization.md#keep-local-git-work) of a Flight Kit or project, including tracked edits. |
| Ask an agent to set up my copy | [Review the same plan in JSON](installation.md#agents-and-scripts) |
| See what Deck owns | Run `./check.sh` for the theme or `./check.sh --flight-kit "$HOME/flight-kit"` for your copy. |

When restoring a copy, check `packages.missing` in the [JSON report](installation.md#agents-and-scripts) before installing anything. If you see `other-kit`, inspect the kit already linked on that machine. Keep the original path and recovery files intact.

## How do I bring my JotDown notes with me?

`--with-jotdown` installs the plugin. Your notes live in [a separate folder](https://github.com/arpitjalan/omarchy-jotdown/blob/1468c7968f32901369f01d8b3e7233a2fbcb1be1/README.md#where-notes-live), usually `~/Documents/JotDown`. Check the folder shown in JotDown before moving machines. Wait for saves to finish, close the overlay and back up that folder privately, including `trash/` and modification times.

On the replacement, let sync finish or [restore the backup into a new folder](personalization.md#restore-a-private-folder). Keep any existing notes separate. Open JotDown with **Super+Ctrl+J** and press **Ctrl+O**. Use **←** to go up a folder, highlight the restored folder and press **Enter**. Check a recent note and its date. Switch back the same way to see the previous notes.

## Can I edit these files after setup?

Yes. Add a shortcut to `bindings.lua`, a line to `mpv.conf` or pick another theme. The kit keeps working and you can still add packages. A check marks a file you took over as `preserved`.

## What if I want less?

**Skip an app.** Leave it out of your copy's `packages.list` before setup. Deleting a line later leaves installed software in place.

**Undo a Deck change.** [Preview recovery](installation.md#interruptions-and-removal) for Dawn or your Flight Kit. Undo uses the record of what Deck changed. It takes out Deck's own lines and keeps installed packages, personal files and later edits.

**Remove something I already had.** Document that choice in your own Flight Kit. Check what depends on it, use the appropriate Omarchy command separately and verify the result. Stock Deck and the starter have no removal list. Deck never executes scripts from your kit.
