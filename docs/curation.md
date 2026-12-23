# How we chose the starting setup

First selection · 21 December 2026

The first trial paired Starship Dawn with three applications, volume keys and an optional notes workflow. JotDown has since been [deprecated in favor of Logbook](handbook.md#notes). We chose those pieces so someone could open a terminal, edit a project and capture a thought using familiar Omarchy keys.

**Today there are two choices.** On a fresh workstation, `./install.sh` offers Dawn and leaves applications and shortcuts alone. For the app selection below, [copy the starter Flight Kit](../config/README.md#keep-a-personal-file-in-flight-kit) and review it separately. Your copy holds the editable settings and package list. The shortcut definitions stay in Deck.

## The first session

| Experience | First trial | What remains under the user's control |
| --- | --- | --- |
| Open the session | Public [Starship Dawn](https://github.com/arpitjalan/omarchy-starship-dawn), starting with Flight 14 Dawn. Deep teal behind ivory text, a rose-to-apricot focus border. | Keep an existing theme, wallpaper or checkout. Use Omarchy's own picker. |
| **Super+Enter** | Ghostty with [12 pt text](../flight-kit/ghostty/deck.conf). | Keep the generated theme include, font family, login shell and system scaling. Review a change of terminal. |
| **Super+Shift+N** | Zed with Omazed, [unified diffs, the project panel on the left and fewer panel buttons](../flight-kit/zed/settings.json). | Preserve font sizes, extensions, AI choices and existing preferences. Review text associations separately. |
| **Super+Ctrl+J**, now deprecated | Offer the public [JotDown](https://github.com/arpitjalan/omarchy-jotdown) plugin and [one shortcut](../config/hypr/jotdown.lua). | Explain the plugin's service and local note storage. Add the binding only with the enabled plugin and a free chord. Never touch notes on removal. |
| **Super+Ctrl+↑ / ↓** | [Repeatable volume keys](../config/hypr/volume.lua) for keyboards without a media row. | Skip conflicting bindings. Keep the Omarchy menu, power panel, window swaps and built-in shortcut search. |
| Watch a video | [mpv](../flight-kit/mpv/deck.conf) fits large windows within 80% of the screen, holds the final frame and resets zoom and pan between files. | Preserve media associations, controls, language, history, hardware decoding and preferred codecs. |

The [starter package list](../flight-kit/packages.list) includes the three apps and Omazed. Edit the list in your copy, then review the proposed packages and dependencies with `./install.sh --flight-kit "$HOME/flight-kit" --dry-run`. Dawn and JotDown come from separate public archives. JotDown requires an explicit choice.

**Design choices to verify.** The terminal size comes from Flight Kit. The mpv window cap is a trial adjustment from Flight Kit's 60% to 80% to give video more room on a notebook. Test both on a small display and a scaled external monitor before fixing the defaults.

## What Omarchy already provides

The reference is packaged Omarchy **4.6.1-1 stable x86**. `omarchy pkg defaults x86` listed 181 direct entries. None of Flight Kit's 15 base requests appeared there. This compares explicit requests only. An app may already be installed as a dependency or by the owner.

- Keep the [base tools](https://github.com/omacom/omarchy/blob/v4.6.1/install/omarchy-base.packages) and Bash integration. Git, lazygit, fzf, zoxide, Starship, tmux, terminal Herdr, jq, mise and Docker already have upstream owners. Keep Foot and Plain available.
- Use [Omarchy's terminal installer](https://github.com/omacom/omarchy/blob/v4.6.1/bin/omarchy-install-terminal) deliberately. It selects the terminal and seeds only an absent directory. Prepare the base config before adding an include. Verify the actual package and effective default even after exit 0.
- The [Zed installer](https://github.com/omacom/omarchy/blob/v4.6.1/bin/omarchy-install-editor-zed) requests both packages, runs theme setup and opens Zed. [Selecting the editor](https://github.com/omacom/omarchy/blob/v4.6.1/bin/omarchy-default-editor) also changes text handlers. Preview those effects. Do not feed the whole package list blindly to a package manager.
- Keep native tiling, **Super+Tab**, **Super+K** and **Super+Space**. Inspect effective bindings at install time. The packaged defaults are only a baseline.
- Use the public Dawn [wallpaper helper](https://github.com/arpitjalan/omarchy-starship-dawn/blob/25f8a859b8cade302baa353131e532f593d4b13d/setup-wallpapers) as the source map. It looks up six images on the machine. Never redistribute the photographs or replace a conflicting theme. Review missing assets before switching.

## Flight Kit audit

We reviewed 15 package requests, 23 setup tasks and 18 Stow files against the [public starter](../flight-kit/). We kept the parts someone could try in a first session, change independently and undo without an account.

- **Deck** offers Dawn and the six wallpapers already on the workstation.
- **The starter** pairs Ghostty, Zed and mpv with small native settings. Omazed follows the active theme. Volume keys are optional. JotDown needs explicit consent and is deprecated.
- **Omarchy** continues to manage system updates, hardware, shell defaults and window behavior.
- **Your copy** is the place for extra packages, project tools and personal settings. Keep accounts, credentials and machine-specific policy out of a public template.

## Verify the selection

Run `./tests/curation.sh` with Bash, jq and Lua. On Omarchy the script compares package names with the platform defaults and local package metadata. It checks the JSON preferences and records Lua calls without connecting to Hyprland. If Ghostty and mpv are available it validates the terminal settings and plays one synthetic frame with no display or audio. Skipped checks are printed.

See the [appearance trial](appearance.md) and [workstation trial](workstation.md) for results in a live guest. The first trial found mpv already installed as a dependency of `owe`. Check package presence and install reason before requesting a package or offering removal.
