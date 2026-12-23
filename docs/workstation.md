# A working day in the guest

First trial · 21 December 2026

We applied the selection manually to the [Omarchy 4.6.1 guest](appearance.md). The table records what we observed in that trial.

**To try the same combination today**, run `./install.sh` for Dawn, then [copy and preview the starter Flight Kit](../config/README.md#keep-a-personal-file-in-flight-kit) for the apps and volume keys. The trial used JotDown for notes, which is now [deprecated in favor of Logbook](handbook.md#notes). You can also use Flight Kit alone to keep your current theme. See [installation and recovery](installation.md) for the current commands.

## What worked

| Try it | Observed in the guest |
| --- | --- |
| **Super+Enter** | Opened Ghostty 1.4.0 on the current workspace. Omarchy's terminal binding was unchanged. |
| **Super+Shift+N** | Opened Zed 1.30.2. Omazed 2.3.1 kept its theme and font settings alongside Deck's four preferences. |
| **Super+K** and **Super+Esc** | Opened the normal shortcut search and the System menu. The latter includes lock, suspend, restart and shutdown. |
| **Super+Ctrl+D** and **Super+Ctrl+P** | Display opened. The Power binding remained present. This battery-free VM hid the battery panel with and without Deck. |
| **Ctrl+Alt+Tab** and **Ctrl+Alt+Shift+Tab** | Focus moved to a second virtual output at scale 2 and back to the original at scale 1. |
| **Super+Ctrl+↓ / ↑** | Lowered the virtual sink from 100% to 95% and restored it. Both bindings reported repeat enabled. |
| **Super+Ctrl+J** | With notes declined there was no Deck binding. After enabling JotDown, a note typed on workspace 2 reopened on workspace 1. Its Markdown file survived removal byte-for-byte. |
| Play two local clips | mpv reset zoom and both pan offsets on the next file and held the final frame. The MP4 handler remained Omaview. |
| Make a change | Ghostty read 12 → 14 → 12 pt as one personal line was added and removed. The font family and Dawn colors stayed intact. A personal **Super+Ctrl+Y** shortcut appeared in Help, advanced the wallpaper and disappeared when its line was removed. |

[![A sample note reopened in JotDown above Ghostty and Zed.](screenshots/jotdown.png)](screenshots/jotdown.png)

## How to repeat the trial

These steps reconstruct the original manual trial. Use a disposable guest with a US layout, no personal files and no accounts. Start from a clean snapshot so the installer and the manual trial do not both add the same settings.

1. Record the current terminal, editor and text and video handlers. Use `xdg-terminal-exec --print-id`, `omarchy default editor` and `xdg-mime query default` for `text/plain` and `video/mp4`. Check installed packages first. **mpv was already installed through `owe`** despite its absence from Omarchy's direct package list.
2. For this offline trial we used cached packages and reproduced Omarchy's terminal selection in the guest. Start from the shipped Ghostty config, select Ghostty through the terminal preference list, then add [the Ghostty preference](../flight-kit/ghostty/deck.conf) and [the two includes](../config/README.md#make-the-terminal-a-little-bigger). Keep the generated color include. Run `omazed setup` before merging [Zed's four keys](../flight-kit/zed/settings.json). `omarchy default editor zed` records `zeditor` and refreshes text associations. Test those effects separately from installing the package.
3. Run [the shortcut check](../config/README.md#check-the-deck-shortcuts) before adding anything. Compare with `omarchy menu keybindings --print`. In a clean guest, include [volume.lua](../config/hypr/volume.lua) from the user's Hyprland bindings. Verify the actual keys. Keep notes absent on the first pass.
4. For the opt-in pass, review [JotDown 0.2.0](https://github.com/arpitjalan/omarchy-jotdown/tree/1468c7968f32901369f01d8b3e7233a2fbcb1be1). This plugin runs an unsandboxed overlay and service. The guest used a local Git bundle of that revision with `omarchy plugin add` and currency lookups disabled. Confirm the plugin is enabled, then include [jotdown.lua](../config/hypr/jotdown.lua) if the chord is free. Open the note, type, close and reopen across workspaces. Wait for the save. Remove only the trial binding and plugin, then compare the note checksum.
5. Include [the mpv preferences](../flight-kit/mpv/deck.conf) in the guest's mpv config. Play two clips, change zoom and pan on the first, advance and check the second. Check file associations again. Try [the personal edits](../config/README.md) and [the theme round trip](appearance.md).

## Before and after changing shortcuts

Before setup, `./config/hypr/check.sh` examines the bindings Hyprland reports, including unnamed ones. It uses `xkbcli` to resolve physical codes from Wayland's leading layout. In a second clean guest it identified an unnamed `code:111` as Up and `code:54` as J on Dvorak. It left the test binding untouched. It conservatively counts matches in other submaps. It cannot see remaps outside the compositor. Run `./tests/shortcuts.sh` for offline tests with synthetic binding lists and real XKB layouts.

On Omarchy 4.6.1, opening a third-party launcher entered a separate Hyprland submap. With that launcher open, new Deck volume shortcuts raised the guest volume from 40% to 45% and lowered it to 40%. The launcher stayed open. Existing installs keep their original bindings.

Once Ghostty and Zed are the defaults and the volume keys are active, run `./tests/workstation.sh` in the guest with notes declined, enabled and removed. It prints JSON and exits nonzero on a failed check. It checks the reference session's symbolic keys, descriptions, repeat flags and defaults. It caught a stale notes shortcut after disabling the plugin. Press the keys too. For a Dawn-only install, use `./check.sh` instead.

In the second guest we ran `omarchy install terminal ghostty` and `omarchy install editor zed` after staging the packages offline. The first seeded the terminal config and selected Ghostty. The second ran Omazed and opened Zed. Selecting Zed as the editor changed the recorded editor from `plain` to `zeditor`. The text launcher, Markdown handler (Omawrite) and MP4 handler (Omaview) stayed in place. Zed displayed a software GPU warning in the VM.

## Floating video

The first guest tiled mpv. In a second trial we temporarily floated mpv in the guest and used software rendering (`--vo=wlshm`). On a single 1280 × 800 output a 1920 × 1080 clip opened at 1024 × 576 and a 320 × 180 clip kept its size. Both held the final frame. With a second 1920 × 1080 output at scale 2, the original output instead showed 768 × 432 and 160 × 90 windows. Keep the 80% setting as a maximum. Leave placement and monitor scaling to the user.

Run `./tests/mpv-window.sh` as an unprivileged user for a separate repeatable check. It starts a private headless Sway display at 1280 × 720, generates four clips with FFmpeg and checks the floating window dimensions and final frame with swaymsg, jq and socat. Missing tools produce a skip. Sway is a test dependency only.

**Limits.** The guest used software rendering and a sample project with language servers disabled. Mixed-scale behavior and the battery panel need real hardware checks. Live package downloads, first-login automation, upgrades and recovery are separate tests.
