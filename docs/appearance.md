# Starship Dawn on Deck

Omarchy 4.6.1-1 · 21 December 2026

The design test comes from [Arpit Jalan's account of making Dawn](https://www.arpitjalan.com/posts/starship-dawn-a-dark-theme-for-omarchy/). Put the editor where the rocket was. Can you still see the light from the photograph in the work you do?

[![Ghostty shows a selected command and a Git diff beside a focused Zed window on a notebook-sized display.](screenshots/dawn-notebook.png)](screenshots/dawn-notebook.png)

[Wide view, Ghostty focused · 1920 × 1080](screenshots/dawn-wide.png) · [Notebook view, Zed focused · 1440 × 900](screenshots/dawn-notebook.png)

Both are real, unscaled guest captures with a synthetic project. The sample diff changes two colors back to Dawn's values. The project panel was toggled closed for this view. See [how the apps were configured](workstation.md).

## Try the colors without changing your session

Run this from Deck on Omarchy with `omarchy-themes-backgrounds` installed. It requires no elevated privileges.

```bash
trial=$(mktemp -d)
./themes/prepare-dawn.sh "$trial" &&
    omarchy agent look theme "$trial/starship-dawn" --out "$trial/preview.png"
```

Open the printed preview path. Delete just that trial directory when finished. The preview is Omarchy's illustration. The captures above show the actual apps.

[prepare-dawn.sh](../themes/prepare-dawn.sh) downloads [Dawn at 5f50196](https://github.com/starbayhq/starship-dawn/tree/5f501966b4096427ced56cc869866d0b5b71fcb6) over HTTPS. For offline work pass the same GitHub source tarball as a second argument. It checks the archive's SHA-256 before unpacking and running Dawn's own `setup-wallpapers`. A different archive needs a fresh review. The helper creates a new `starship-dawn` under the supplied directory and prints just that path on success. It leaves existing destinations, including broken links, alone. It never selects the theme or runs the theme installer.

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

This trial used Dawn at 25f8a85. The pinned revision after it changes one color, the green behind btop's selected row, where the accent now measures 5.04∶1 instead of 3.54∶1. The guest trial hasn't been repeated with it.

- Flight 14 Dawn appeared first. Six calls to `omarchy theme bg next` visited Starbase Liftoff, Engine Cluster, Morning Pad, Tree Tops, Kanagawa and Flight 14 Dawn again. A missing Kanagawa image stopped preparation before publishing a partial theme.
- Ghostty's 12 pt JetBrainsMono Nerd Font stayed legible beside Zed at scale 1. In Ghostty, ivory on ink measured **10.79∶1** by relative luminance. Selected text used brighter ivory on green (**5.89∶1**). Omazed used its own translucent apricot selection.
- The focused border ran from rose to apricot. A real Git diff showed sage additions and coral deletions. Both open apps followed Dawn → Tokyo Night → Dawn without restarting. We checked their process IDs, generated colors and the visible windows.
- An existing theme, linked destinations and a personal background were preserved. These were isolated tests. A physical notebook, scaled monitor and user acceptance trial remain open.
- The separate theme helper added a public Git theme over HTTPS without changing the active colors, wallpaper or shell settings. Omarchy listed the checkout in `omarchy theme extras`. A second run kept the existing copy. Selecting it through the picker, switching back and removing it with Omarchy all worked.

`./tests/appearance.sh` checks conflicts and a damaged archive offline. Add `--online` or a local archive path to compare the six images byte-for-byte with the local package and run Omarchy's native preview check on smaller copies. This does not touch the active session.

## Sources

Dawn remains [independently installable](https://github.com/starbayhq/starship-dawn#installation). The snapshot includes its [MIT license](https://github.com/starbayhq/starship-dawn/blob/5f501966b4096427ced56cc869866d0b5b71fcb6/LICENSE) and [credits and wallpaper notices](https://github.com/starbayhq/starship-dawn/blob/5f501966b4096427ced56cc869866d0b5b71fcb6/NOTICE.md). Wallpaper files come from the user's local Omarchy package, tested at `2026.12.01-1`. Flight 14 Dawn is a SpaceX photograph. Keep full-photo captures local and review screenshots before publication.
