# Starbay Deck

**Your workstation. At your command.**

[deck.starbayhq.com](https://deck.starbayhq.com) · [Starbay on GitHub](https://github.com/starbayhq)

Deck is an opinionated, personal Linux workstation built on [Omarchy](https://omarchy.org/), a Linux desktop that you mostly use from the keyboard. Deck adds five parts to it. Use all of them, or only the ones you like.

[![A desktop with The Great Wave as its wallpaper, a dark search window in the middle, a dock along the bottom and a black arrow for a cursor.](docs/screenshots/desktop.webp)](https://deck.starbayhq.com)

*Omarchy with all of Deck's plugins turned on, in Starship Dawn's colors. Hatchway is open in the middle, Dockside is at the bottom, and Comet is the arrow on the right. The wallpaper is Hokusai's The Great Wave off Kanagawa, one of the theme's six.*

| Part | What it is | When you get it |
| --- | --- | --- |
| [**Starship Dawn**](https://github.com/starbayhq/starship-dawn) | The theme. It sets the colors of your desktop, from the terminal to the line around a window, and comes with six wallpapers. | On when you install Deck |
| [**Hatchway**](https://github.com/starbayhq/hatchway) | The launcher. Press a key and type a few letters to open an app, find a file or paste something you copied earlier. | Off until you [turn it on](#turn-on-the-plugins) |
| [**Dockside**](https://github.com/starbayhq/dockside) | The dock. A row of icons that shows which apps are open, and on which workspace. | Off until you [turn it on](#turn-on-the-plugins) |
| [**Systems**](https://github.com/starbayhq/systems) | A bar widget and desktop app for checking system activity. | Off, [turn on either or both](docs/installation.md#systems-desktop) |
| [**Starship Afterglow**](https://github.com/starbayhq/starship-afterglow) | A second theme in the picker. | Available, unselected |
| [**Bash sunrise**](docs/appearance.md#show-the-sunrise-in-bash) | A greeting and matching Fastfetch logo. | Off |
| [**Comet**](https://github.com/starbayhq/comet) | The cursor. A mouse pointer that you can find at a glance. | Off until you [turn it on](#turn-on-the-plugins) |
| [**Flight Kit**](flight-kit/) | Your settings. A folder of text files that says which apps you want and how they are set up. | [Yours to add](#take-the-starter-flight-kit-for-a-spin) |

Your other themes, apps and shortcuts stay in place. [Open the Deck handbook](docs/handbook.md) to see what changes, make your first edit or bring your existing setup.

## Try Deck

**v0.1 is in testing.** Start with a fresh [Omarchy 4.6.3](docs/v0.1.md#running-in-a-virtual-machine) in a virtual machine you can throw away. We haven't tested physical hardware yet. Clone Deck and run these commands as the signed-in user. The installer asks before applying changes.

```sh
git clone https://github.com/starbayhq/deck.git
cd deck
./install.sh --dry-run
./install.sh
./check.sh
```

Keep the `deck` folder. To go back, run `./uninstall.sh` from it. It shows the changes and asks first. [See what undo keeps](docs/installation.md#interruptions-and-removal).

On a fresh login, try **Super+2** to see Dawn on an empty workspace and **Super+1** to return. Use **Super+Ctrl+Space** to pick a wallpaper. If the look is all you wanted, you're done. [Preview Dawn](docs/appearance.md#try-the-colors-without-changing-your-session) or [review setup and recovery](docs/installation.md).

Run `./tools/sunrise.sh` to preview [Dawn’s sunrise in Bash](docs/appearance.md#show-the-sunrise-in-bash) on your terminal’s background. Add `--apply` to use it in Fastfetch. New terminals stay quiet. The small startup greeting is a separate choice with `./tools/sunrise.sh --bash`.

## Turn on the plugins

Setup also installs four plugins for the Omarchy desktop. Each stays off until you turn it on.

- [**Hatchway**](https://github.com/starbayhq/hatchway) is a launcher for your apps, files and clipboard. Open it with **Ctrl+Alt+Space**.
- [**Dockside**](https://github.com/starbayhq/dockside) is a dock that groups your open apps by workspace.
- [**Comet**](https://github.com/starbayhq/comet) is a cursor that is easy to find.
- [**Systems**](docs/installation.md#systems-desktop) shows computer activity in the bar. You can enable its desktop app independently.

Turn them all on, or name the ones you want.

```sh
./enable.sh all
./enable.sh comet
```

It says what changes and asks first. Run `./enable.sh` on its own to see which ones are on. Plugins run inside Omarchy's shell, without a sandbox. [Turn one off, update it or leave them all out](docs/installation.md#the-four-plugins).

## Take the starter Flight Kit for a spin

[![A real Git diff in Ghostty beside Zed, both using Starship Dawn.](docs/screenshots/dawn-notebook.png)](docs/appearance.md)

*Ghostty and Zed as the starter sets them up. [See the wide view and the story behind the colors](docs/appearance.md).*

A Flight Kit is your own folder of app settings and packages, and Deck comes with a small one to start from. Copy the [starter](flight-kit/) once to a **new** directory. If you have a Flight Kit already, leave it in place and borrow the pieces you like.

```sh
mkdir "$HOME/flight-kit" && cp -R flight-kit/. "$HOME/flight-kit/"
```

The starter makes Ghostty and Zed your default terminal and editor, configures mpv and adds **Super+Ctrl+↑ / ↓** for volume. Review your copy before setup.

- In `~/flight-kit/packages.list`, remove apps you don't want. Zed needs a Vulkan driver. In a virtual machine, run `omarchy pkg add vulkan-swrast` first. To skip Zed, remove both `zed` and `omazed`.
- In `~/flight-kit/options.list`, uncomment `--keep-terminal`, `--keep-editor` or `--skip-volume` to keep your current choices.
- For notes on one key, [add Logbook](config/README.md#keep-notes-on-one-key) after setup.

Run these commands from Deck. The preview lists missing packages and their dependencies. Installing packages requires sudo.

```sh
./install.sh --flight-kit "$HOME/flight-kit" --dry-run
./install.sh --flight-kit "$HOME/flight-kit"
./check.sh --flight-kit "$HOME/flight-kit"
```

With the starter defaults, **Super+Enter** now opens Ghostty and **Super+Shift+N** opens Zed. **Super+K** shows shortcuts. [Using a software-only VM?](docs/v0.1.md#running-in-a-virtual-machine) Zed may warn about the virtual GPU.

## Make your first edit

Open your copy's terminal settings in your default editor.

```sh
omarchy launch editor "$HOME/flight-kit/ghostty/deck.conf"
```

If Zed asks about an unrecognized project, **Stay in Restricted Mode** is enough for this edit. Change `font-size = 12` to `font-size = 14` and save. Then press **Ctrl+Shift+Comma** in Ghostty to reload its settings. Your open window changes right away. Set it back to `12` and reload to undo. No installer rerun needed. If nothing changes, run `./check.sh --flight-kit "$HOME/flight-kit"` from Deck to see the effective size and [check for a personal override](config/README.md#make-the-terminal-a-little-bigger).

Keep your copy in place while the apps use it. [Make another edit](config/README.md) or [bring existing settings](docs/personalization.md). To disconnect the kit, run `./uninstall.sh --flight-kit "$HOME/flight-kit"` from Deck. Your copy, packages and notes stay. Undoing Dawn is separate.

## Ask your agent

Open the Deck checkout in your coding agent and try this.

> Create my Flight Kit in `~/flight-kit`. Make Ghostty 14 pt, put Zed’s project panel on the right, and add `tree`. Keep my current launchers and shortcuts. Show me the preview before installing anything.

The [agent guide](flight-kit/AGENTS.md) travels with your copy. Next time, open that folder and ask for a change in plain language. You can also edit the same files by hand.

## Check a running desktop

Run [`./doctor.sh`](docs/doctor.md) for a read-only check of memory, recent out-of-memory events, storage, old jobs, the shell and user services. No Flight Kit or installation is required. `./doctor.sh --share` prints a reduced report for you to review.

Before an update, [save a local baseline](docs/doctor.md#compare-checks) and compare afterwards. For development, try a [disposable browser or display](docs/isolated-gui.md) or [disk-backed scratch space](docs/doctor.md#disk-backed-scratch-space).

## Project notes

- [v0.1 release checklist and walkthrough](docs/release.md)
- [Curation decisions](docs/curation.md) · [First working session](docs/workstation.md)
- [Installation, JSON previews and removal](docs/installation.md) · [What we tested](docs/personalization.md)
- [v0.1 preview notes](docs/v0.1.md) · [Contributing and running tests](CONTRIBUTING.md)
- [Build and test the website](https://github.com/starbayhq/deck/tree/main/website#run-locally)

## Part of Starbay

[Starbay](https://www.starbayhq.com/) is a home for independent, open-source projects for personal computing, developer productivity and AI.

- [**Pilot**](https://pilot.starbayhq.com/) is the AI agent you talk to every day.
- [**Outpost**](https://outpost.starbayhq.com/) sets up and maintains your own always-on development server.
- [**Logbook**](https://logbook.starbayhq.com/) is your notebook.
- [**Deck**](https://deck.starbayhq.com/) is a personal Linux workstation built on Omarchy.

Each one is useful without the others. Deck doesn't install them.

## Credits and license

Deck is built on [Omarchy](https://omarchy.org/) and uses its commands, themes and wallpapers. [Starship Dawn](https://github.com/starbayhq/starship-dawn), [Hatchway](https://github.com/starbayhq/hatchway), [Dockside](https://github.com/starbayhq/dockside) and [Comet](https://github.com/starbayhq/comet) are part of Deck. Each has its own repository, license and credits, and you can use it without Deck. See the [wallpaper sources and photo credits](docs/appearance.md#sources).

Deck's code and documentation are available under the [MIT License](LICENSE). The license doesn't cover the Starbay names and logos, or the photographs visible in screenshots.
