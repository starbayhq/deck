# Make it yours

For the look alone, [install Dawn](../README.md#try-deck). **Super+Ctrl+Space** picks a wallpaper. **Super+Ctrl+T** switches themes. You can [add another theme](../docs/appearance.md#add-a-theme-without-switching) without activating it.

## Keep a personal file in Flight Kit

[Start with a copy](../README.md#take-the-starter-flight-kit-for-a-spin) or use your existing kit. Run `./check.sh --flight-kit "$HOME/flight-kit"` from Deck with your copy's path. Look for the linked source before you edit. If the path is preserved, use `readlink -f` to find the file your app reads.

Edit your copy in place. The app sees the change when it reads its settings again. Keep the kit where it is while the links are active.

| Edit in your Flight Kit | Linked file on a fresh setup |
| --- | --- |
| [`ghostty/deck.conf`](../flight-kit/ghostty/deck.conf) | `~/.config/ghostty/deck.conf` |
| [`mpv/deck.conf`](../flight-kit/mpv/deck.conf) | `~/.config/mpv/deck.conf` |
| [`zed/settings.json`](../flight-kit/zed/settings.json) | `~/.config/zed/global_settings.json` |

The links in the table show the starter for reference. See [setup order and recovery](../docs/personalization.md) for existing files or Stow links. You can also [add a private web app](../docs/personalization.md#add-a-private-web-app) without putting its address in your kit.

## Make the terminal a little bigger

Try **Ctrl+Plus** in Ghostty, then **Ctrl+0** to reset. To keep a larger size, change the existing line in `~/flight-kit/ghostty/deck.conf` from 12 to 14.

```ini
font-size = 14
```

Save, then press **Ctrl+Shift+Comma** in Ghostty to reload its settings. A new window alone keeps the old size while Ghostty is running. Check the size in your settings with `ghostty +show-config --changes-only=false | grep '^font-size '`. Set the line back to 12 and reload to undo. This line also wins over `omarchy display text size`, which keeps scaling everything else.

**If the size stays the same**, check the last lines of `~/.config/ghostty/config`. The starter setup keeps Omarchy's theme and font family and adds these includes.

```ini
config-file = "deck.conf"
config-file = ?"config.user"
```

Ghostty reads `config.user` last. If that file already sets your size, edit its existing line. A personal setup may have just the second include. Restore the previous value to undo. Leave the main config and any Stow link in place.

Run `./check.sh --flight-kit "$HOME/flight-kit"` from Deck to see linked sources and preserved paths side by side. A preserved `config.user` can control the size even with a working `deck.conf` link. If the main `config` is itself a personal link, follow that file's includes.

## Bring your own player and editor settings

**mpv.** To give a floating video less space, change `autofit-larger` in `~/flight-kit/mpv/deck.conf` to `60%x60%`. Open a large video in a floating window. Restore `80%x80%` to undo. If your own `~/.config/mpv/mpv.conf` sets a cap after `include=~~/deck.conf`, change that line instead. An existing personal link to `mpv.conf` can own playback entirely.

**Zed.** In `~/flight-kit/zed/settings.json`, change `project_panel.dock` from `"left"` to `"right"`. Toggle the panel with **Ctrl+Shift+E**. Change it back to undo. Zed reads the global file before `~/.config/zed/settings.json`. Check the latter for a local override if your edit seems to have no effect.

## Find the right place

| I want to… | Where to start | See the result or undo it |
| --- | --- | --- |
| Change the wallpaper | Use **Super+Ctrl+Space** for Omarchy's background switcher. | Pick any image, then pick First Light to return to the default on new installations. `omarchy theme bg current` prints its name. |
| Try another theme | Use **Super+Ctrl+T**. | Choose a stock theme. Switch back to Starship Dawn in the same picker. Omarchy generates the app colors. |
| Change how diffs look | In `~/flight-kit/zed/settings.json`, find `diff_view_style`. The starter uses unified diffs. | Open a diff. Restore the previous value to undo. |
| Add a shortcut | Open **Super+K** and check the chord. Put a new `o.bind` in `~/.config/hypr/bindings.lua`. | Save, check `hyprctl configerrors` and search again. Remove just your new line to undo. Deck keeps your line when you undo the kit. |
| Play, pause and skip from the keyboard | [Add three shortcuts](#control-music-without-media-keys) for keyboards without media keys. | Start a song and press them. Remove your lines to undo. |
| Keep a note | [Add Logbook's Quick Log](#keep-notes-on-one-key) on **Alt+A**. | Press it again to hide the window. Remove your line to undo. Your notes stay where Logbook keeps them. |
| Close the player when a playlist ends | In `~/flight-kit/mpv/deck.conf`, change `keep-open=yes` to `keep-open=no`. | Play a short file. Change it back to hold the last frame again. |
| Add an app | Edit [`packages.list`](../flight-kit/packages.list) in your Flight Kit copy. | Preview again and review the package transaction before installing. |

Use `./uninstall.sh --flight-kit "$HOME/flight-kit" --dry-run` to preview removing Flight Kit changes. Use `./uninstall.sh --dry-run` separately for Dawn. [Installation and recovery](../docs/installation.md) explains what stays behind.

## Check the Deck shortcuts

The volume shortcuts live in Deck. Flight Kit setup offers them by default. In an Omarchy session, run `./config/hypr/check.sh` from this checkout. It reads Hyprland's active bindings, the keyboard map and Omarchy's plugin list. It does not edit files, reload Hyprland or enable plugins.

| File | What it adds | When to leave it out |
| --- | --- | --- |
| [volume.lua](hypr/volume.lua) | **Super+Ctrl+↑ / ↓** adjusts volume while held | Either arrow shortcut is occupied. |

An occupied shortcut may already be yours. Even a matching description is a reason to leave it alone. Check **Super+K** before deciding. Review unusual per-device layouts and hardware remaps separately.

If you prefer to manage shortcuts yourself, leave them out of Flight Kit setup. For a free shortcut you want, copy the corresponding `o.bind` lines into `~/.config/hypr/bindings.lua` once. Keep the surrounding file intact. Save, check `hyprctl configerrors`, then press the keys. Repeating the check should now report those keys as taken. To undo, remove only the lines you added.

Agents can use `./config/hypr/check.sh --json`. Exit 0 means the choices are available or skipped. Exit 1 means at least one conflict. Exit 2 means the inspection could not finish. Resolve the problem reported on stderr before editing. An available key still requires a decision to add it.

## Add one shortcut of your own

Want to cycle through the six Dawn wallpapers without opening the picker? Try `omarchy theme bg next` once. If **Super+Ctrl+Y** is free in your current layout, add the following to your own `bindings.lua`.

```lua
o.bind("SUPER + CTRL + Y", "Next wallpaper", "omarchy theme bg next")
```

Save, check `hyprctl configerrors` and try the shortcut. Remove the line to undo.

## Control music without media keys

Deck's volume keys help on a keyboard without a media row. These three do the same for whatever is playing, through Omarchy's own media controls. Look for **Super+Ctrl** with **;**, **'** and **/** in **Super+K** first. Omarchy leaves them free, but on another keyboard layout pick keys you can press without Shift.

```lua
o.bind("SUPER + CTRL + slash", "Play or pause", { ipc = "media.playPause" })
o.bind("SUPER + CTRL + semicolon", "Previous track", { ipc = "media.previous" })
o.bind("SUPER + CTRL + apostrophe", "Next track", { ipc = "media.next" })
```

Add the ones you want to your own `bindings.lua`, save and check `hyprctl configerrors`. Remove the lines to undo.

## Keep notes on one key

[Logbook](https://logbook.starbayhq.com/) is a notebook you run yourself. Your notes are Markdown files in one folder. [Try it on this computer](https://github.com/starbayhq/logbook#try-it) or [run it on a server](https://github.com/starbayhq/logbook#run-it-on-a-server) for all your devices. It is a separate project, so Deck neither installs nor removes it.

Its small window, [Quick Log](https://github.com/starbayhq/logbook/blob/main/docs/entry-window.md), needs Chrome, Chromium, Brave or Edge. From the Logbook folder, copy the script.

```sh
install -D desktop/logbook-entry ~/.local/bin/logbook-entry
```

If **Alt+A** is free, add this line to your own `bindings.lua`. If Logbook runs on a server, use its address instead, such as the HTTPS one from Tailscale.

```lua
o.bind("ALT + A", "Quick Log", "~/.local/bin/logbook-entry http://127.0.0.1:1248")
```

Save, check `hyprctl configerrors`, press **Alt+A** and sign in once. The same key hides the window. To undo, remove the line and `~/.local/bin/logbook-entry`. Your notes stay.
