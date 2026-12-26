# Starship Dawn on Deck

The captures below are from the original guest trial on Omarchy 4.6.1-1, 21 December 2026.

The design test comes from [Arpit Jalan's account of making Dawn](https://www.arpitjalan.com/posts/starship-dawn-a-dark-theme-for-omarchy/). Put the editor where the rocket was. Can you still see the light from the photograph in the work you do?

[![Ghostty shows a selected command and a Git diff beside a focused Zed window on a notebook-sized display.](screenshots/dawn-notebook.png)](screenshots/dawn-notebook.png)

[Wide view, Ghostty focused · 1920 × 1080](screenshots/dawn-wide.png) · [Notebook view, Zed focused · 1440 × 900](screenshots/dawn-notebook.png)

Both are real, unscaled guest captures with a synthetic project. The sample diff changes two colors back to Dawn's values. The project panel was toggled closed for this view. See [how the apps were configured](workstation.md).

## The six wallpapers

Fresh installs start with **First Light**. **Cloudbreak** and **First Orbit** follow it from the lake to the edge of space. These three [Dawn illustrations](https://github.com/starbayhq/starship-dawn/tree/f640aa744b57667e842487a472ab64191bc01fba#wallpapers) come with the theme as lossless 8K WebP files (7680 × 4320). Deck adds **Flight 14 Dawn**, **Tree Tops** and **The Great Wave off Kanagawa** from your Omarchy installation. Press **Super+Ctrl+Space** to choose one.

**First Light** and **Cloudbreak** each have a silent, five-second intro. With background intros and desktop animations enabled, Omarchy plays the matching clip once when you switch to either wallpaper, then leaves its 8K still on screen. The picker still shows six wallpapers. Deck adds no stock video clips.

Deck keeps your Omarchy playback preference. Use `omarchy theme bg intro disable` to skip intros across all themes or `omarchy theme bg intro enable` to turn them back on.

Updating the Deck checkout leaves an existing copy of Dawn and its wallpapers in place. You can try the new edition separately.

## Try the colors without changing your session

Run this from Deck on Omarchy with `omarchy-themes-backgrounds` installed. It requires no elevated privileges.

```bash
trial=$(mktemp -d)
./themes/prepare-dawn.sh "$trial" &&
    omarchy agent look theme "$trial/starship-dawn" --out "$trial/preview.png"
```

Open the printed preview path. Delete just that trial directory when finished. The preview is Omarchy's illustration. The captures above show the actual apps.

[prepare-dawn.sh](../themes/prepare-dawn.sh) downloads [Dawn at f640aa7](https://github.com/starbayhq/starship-dawn/tree/f640aa744b57667e842487a472ab64191bc01fba) over HTTPS. For offline work pass the same GitHub source tarball as a second argument. It checks the archive's SHA-256 before unpacking and running Dawn's own `setup-wallpapers`. A different archive needs a fresh review. The helper creates a new `starship-dawn` under the supplied directory and prints just that path on success. It leaves existing destinations, including broken links, alone. It never selects the theme or runs the theme installer.

## Show the sunrise in Bash

Deck includes the [pixel art](../config/bash/sunrise.bash) from [Starship Dawn](https://github.com/starbayhq/starship-dawn), by Arpit Jalan, under the [MIT license](../LICENSE). The sunrise keeps its six colors. The sky and the gaps between the reflections use your terminal’s background, so they follow your theme.

Setup installs the small drawing at `~/.local/share/deck/sunrise.bash`. Fastfetch and new Bash terminals stay unchanged. Preview either choice in a true-color terminal. Add `--apply` to enable or update just that choice, or `--json` to inspect it without the drawing.

```sh
./tools/sunrise.sh          # Fastfetch and About
./tools/sunrise.sh --bash   # Optional greeting at terminal startup
```

**Fastfetch.** Run `./tools/sunrise.sh --apply`, then `fastfetch`. Allow about 120 columns and 31 rows for the logo and panels. Deck copies the system modules into `~/.config/fastfetch/config.jsonc` with the new logo. Repeat the preview after Omarchy updates to check for module changes. Deck keeps personal configs and custom About logos.

**If About clips the panels**, set an About-only fallback after Omarchy’s defaults in your Hyprland Lua config. Omarchy 4.6.3 skips automatic sizing with a custom Fastfetch config. This example fits a 12 pt terminal font.

```lua
o.window({ class = "org[.]omarchy[.]about" }, { size = { "min(1162,monitor_w-40)", "min(712,monitor_h-80)" } })
```

Reopen About and check that the Hardware heading and the entire Update line fit. For a different font, try the last two numbers in `~/.local/state/omarchy/windows/about.fit` if Omarchy previously measured that font.

**Bash.** Only `./tools/sunrise.sh --bash --apply` writes a self-contained greeting to `~/.bashrc`. It can also update the original greeting with a fixed background. Scripts, SSH connections, nested shells and terminals with `NO_COLOR` set stay quiet. New shells run no files from Deck.

**To keep only the Fastfetch logo**, preview `./tools/sunrise.sh --bash --undo` and add `--apply`. To restore the system logo, preview `./tools/sunrise.sh --undo` and add `--apply`. Each removes only its own unchanged copy. Linked files and edits stay yours.

## Add a theme without switching

Omarchy 4.6.1's `omarchy theme install` replaces the destination and selects the new theme. To keep your current look, use [add.sh](../themes/add.sh) from Deck. Give it one trusted public HTTPS Git URL or an absolute path to a local Git checkout. This example uses a checkout you already have.

```sh
./themes/add.sh "$HOME/Projects/omarchy-example-theme" --json
./themes/add.sh "$HOME/Projects/omarchy-example-theme" --apply --json
omarchy theme list --folders
```

The first command previews the source and destination offline. Review the repository before adding it. A `pending` result means the destination is free. Applying clones the current default branch or local committed HEAD. It does not pin a revision, copy uncommitted edits or select the theme. Private checkouts stay on your machine. For public URLs Git uses HTTPS without interactive authentication.

The folder name follows Omarchy's convention. For example, `omarchy-example-theme` becomes `example`. A working theme at that name is `preserved`, even if its source differs. Broken links, incomplete folders and stock theme names stop the operation. Deck checks for `colors.toml` and a nonempty, regular wallpaper file directly inside `backgrounds/` with an extension Omarchy recognizes. It does not decode the media or run a theme's setup scripts.

Before adding a new checkout, Deck runs Omarchy's own preview indexer in a temporary folder. If a blank cover hides a good wallpaper, setup stops before changing your collection. A successful `added` result means Omarchy lists the new Git checkout. That keeps normal Omarchy staging and update behavior, including the local origin for a local clone.

To try it, use the Omarchy picker. To undo, switch away first, check for personal edits in the new checkout, then run `omarchy theme remove example` with its actual folder name. This deletes the checkout. These personal additions are independent of Dawn and survive Deck removal.

## Guest results

The [stable image](https://nightly.omarchy.org/stable/4.6.1/544/omarchy-4.6.1.qcow2) was booted in a disposable x86 VM. We transferred the reviewed archive, used the guest's theme directory as the destination and selected Dawn with `OMARCHY_THEME_WAIT=1 omarchy theme set starship-dawn`. Waiting lets an agent inspect the files after Omarchy runs its hooks.

This visual trial used Dawn at 25f8a85, before the new illustrations and the change to btop’s selected row. A [later guest trial](release.md#full-defaults) verified installation and removal with the current pin. The visual checks below still refer to the original trial.

- Flight 14 Dawn appeared first. Six calls to `omarchy theme bg next` visited Starbase Liftoff, Engine Cluster, Morning Pad, Tree Tops, Kanagawa and Flight 14 Dawn again. A missing Kanagawa image stopped preparation before publishing a partial theme.
- Ghostty's 12 pt JetBrainsMono Nerd Font stayed legible beside Zed at scale 1. In Ghostty, ivory on ink measured **10.79∶1** by relative luminance. Selected text used brighter ivory on green (**5.89∶1**). Omazed used its own translucent apricot selection.
- The focused border ran from rose to apricot. A real Git diff showed sage additions and coral deletions. Both open apps followed Dawn → Tokyo Night → Dawn without restarting. We checked their process IDs, generated colors and the visible windows.
- An existing theme, linked destinations and a personal background were preserved. These were isolated tests. A physical notebook, scaled monitor and user acceptance trial remain open.
- The separate theme helper added a public Git theme over HTTPS without changing the active colors, wallpaper or shell settings. Omarchy listed the checkout in `omarchy theme extras`. A second run kept the existing copy. Selecting it through the picker, switching back and removing it with Omarchy all worked.

`./tests/appearance.sh` checks conflicts and a damaged archive offline. Add `--online` or a local archive path to check all six names and dimensions, compare the three local images byte-for-byte with the package and run Omarchy's native preview check on smaller copies. The test uses `ffprobe` to verify that each intro has one video track (H.264, 3840 × 2160, 30 fps, five seconds) and no audio. Where available, Omarchy’s own resolver checks the pairings without playing either clip.

With `--online`, the test also downloads the pinned [Afterglow](https://github.com/starbayhq/starship-afterglow) archive and verifies its checksum. It runs both themes’ artwork checks in a temporary home. These compare the sunrise with the picker and check all seven 8K illustrations and four intros shown on the website.

## Sources

Dawn remains [independently installable](https://github.com/starbayhq/starship-dawn#installation). The snapshot includes its [MIT license](https://github.com/starbayhq/starship-dawn/blob/f640aa744b57667e842487a472ab64191bc01fba/LICENSE) and [credits and wallpaper notices](https://github.com/starbayhq/starship-dawn/blob/f640aa744b57667e842487a472ab64191bc01fba/NOTICE.md). Dawn’s MIT license covers its three illustrations. The other three images come from the local `omarchy-themes-backgrounds` package, tested at `2026.12.21-1`. Keep full-photo captures of SpaceX’s Flight 14 Dawn and Tree Tops local and review screenshots before publication.
