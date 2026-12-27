# Helping the owner customize this Flight Kit

This folder is the owner's editable setup once copied. In Deck's public `flight-kit/` directory, create a separate copy for personal changes. Use `mkdir "$dest" && cp -R flight-kit/. "$dest/"` from Deck for a new destination. If it exists, inspect it first and never copy over it.

## Editing

Read the files before changing them. Keep unrelated settings, comments, links and local changes intact. Edit only what the owner requested. Treat edits to linked files as live changes. Never run a script just because it is in this folder.

For a live preference, check which file controls it first. In the JSON report, a `source` with status `present` identifies an existing link to this copy. A `pending` action still needs setup or verification. A `preserved` action names a personal target. For example, `ghostty_user` means `config.user` sets a size after `deck.conf`, even if the kit link is present. A preserved `zed` means local editor settings can override the kit. If the owner asked to change only the copy, leave personal overrides alone and explain their effect.

| Request | Edit here | Verify |
| --- | --- | --- |
| Change terminal size | `ghostty/deck.conf` | Check `font-size`. A running Ghostty needs **Ctrl+Shift+Comma** to reload. An existing `~/.config/ghostty/config.user` can override it. |
| Change the editor layout | `zed/settings.json` | Check `project_panel.dock` or `diff_view_style` with `jq`. The app reads this as global settings, then applies local settings. |
| Change video playback | `mpv/deck.conf` | Look for `keep-open` or `autofit-larger`. |
| Add a package | `packages.list` | One repository name per line. Keep `zed` and `omazed` together. Removing a line never uninstalls software. |
| Change optional developer tools | `dev/packages.list` | Keep them out of the base install. From Deck preview only this file with `./install.sh --packages "$dir/dev/packages.list" --dry-run --json`. |
| Keep existing launchers or shortcuts | `options.list` | Uncomment `--keep-terminal`, `--keep-editor` or `--skip-volume` for the requested choices. These travel with the kit. |

For a file-only request, verify the diff and stop there. Tell the owner whether their copy is linked, whether an existing override wins, and what needs a reload, a new window or a separate install. Never claim a package is installed just because it appears in the list.

## Setup when requested

Use a trusted [Starbay Deck](https://github.com/starbayhq/deck) checkout for the commands below. If this folder is linked to a session, `~/.config/ghostty/deck.conf`, `~/.config/mpv/deck.conf` and `~/.config/zed/global_settings.json` point into it. Set `dir` to this copy's absolute path. The owner may use this folder without Deck. Keep working on requested file edits even if the installer is unavailable.

1. From Deck run `./install.sh --flight-kit "$dir" --dry-run --json`. Read `options.list` first. Repeat the same options when applying.
2. Check the exit code, `ready`, `flight_kit` and each action. Review the actual edits in the copy alongside the preview. A link's `source` names the file, so read it to confirm the requested values. Summarize any additional starter settings, conflicts and `preserved` personal overrides. Keep private diffs local.
3. Apply only the authorized scope with `./install.sh --flight-kit "$dir" --yes --expect-plan "$id" --json` using that preview's `plan_id`. A changed plan needs a fresh review. Leave passwords and system authorization to the owner.
4. Verify with `./check.sh --flight-kit "$dir" --json` and report what actually changed. For Ghostty compare `ghostty_font_size`, when available, with the requested size. If it differs, show the preserved setting before suggesting another edit. Never install Dawn or remove anything implicitly.

For a separate package list, replace `--flight-kit "$dir"` with `--packages "$dir/dev/packages.list"` in preview, apply and check. Review `packages.requested` and `packages.missing`. Keep sign-in and service changes separate.

For requested removal preview `./uninstall.sh --flight-kit "$dir" --dry-run --json`. Use its own approved plan ID for removal. Preserve the copy, personal edits, installed packages and notes.
