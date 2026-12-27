<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.svg">
    <img src="assets/logo.svg" width="96" height="96" alt="A parachute shaped like the rising sun carries a parcel over the water.">
  </picture>
</p>

# Make this Flight Kit yours

From [Starbay](https://starbayhq.com) · [GitHub](https://github.com/starbayhq)

This folder is a starting point for your workstation. Keep one setting, change all of them, or take the files you like into your own Bash or Stow setup. You can put your copy in Git later.

## Start with a copy

From the Starbay Deck checkout, choose a **new** directory. If `~/flight-kit` already exists, leave it alone and pick another name.

```sh
mkdir "$HOME/flight-kit" && cp -R flight-kit/. "$HOME/flight-kit/"
```

Review the files in your copy. You can change them before the first preview. Run the following commands from Deck, using your copy's path.

```sh
./install.sh --flight-kit "$HOME/flight-kit" --dry-run
./install.sh --flight-kit "$HOME/flight-kit"
./check.sh --flight-kit "$HOME/flight-kit"
```

Setup asks before applying. It links the three app files directly from your copy on a fresh workstation. Keep that folder in place. The current theme stays selected. No private repository, Stow or background sync is required.

## Try one change

| In your copy | Try this | See the result |
| --- | --- | --- |
| [ghostty/deck.conf](ghostty/deck.conf) | Change `font-size = 12` to `font-size = 14`. | Press **Ctrl+Shift+Comma** in Ghostty. |
| [zed/settings.json](zed/settings.json) | Change `"left"` to `"right"`. | Toggle the project panel with **Ctrl+Shift+E**. |
| [zed/settings.json](zed/settings.json) | Add `"ui_font_size": 16,` and `"buffer_font_size": 15,` just after the opening brace. | Compare the sidebar and the editor text. Adjust the two sizes independently. |
| [mpv/deck.conf](mpv/deck.conf) | Change `keep-open=yes` to `keep-open=no`. | Play a short video. The window now closes at the end. |
| [mpv/deck.conf](mpv/deck.conf) | Uncomment the two resume settings to let mpv save playback history locally. | Quit partway through a video and reopen it. Check the position and selected tracks. |
| [packages.list](packages.list) | Add a repository package on its own line. | Preview and run setup again to install it. |

The apps read the linked files directly. To undo an edit, change the line back. If the change seems to have no effect, run `./check.sh --flight-kit "$HOME/flight-kit"` from Deck. Look for `Linked to` and `preserved`. A personal file can override one setting while the other settings still come from this kit.

## Optional developer tools

Keep everyday apps in [packages.list](packages.list). On a development machine, [dev/packages.list](dev/packages.list) adds GitHub CLI for working with pull requests and LazyDocker for inspecting containers. Remove either line if you don't use it. The base setup ignores this list.

From Deck, preview the list in your copy. Run the next two commands only if you want those packages.

```sh
list="$HOME/flight-kit/dev/packages.list"
./install.sh --packages "$list" --dry-run
./install.sh --packages "$list"
./check.sh --packages "$list"
```

Sign-in and service setup are separate. To make another group, copy the list, replace the names and pass the new path to `--packages`. Removing a list leaves installed software in place.

## Take your kit to another machine

If you keep your copy in Git, [.gitignore](.gitignore) skips untracked files such as `preview.json`, logs and `.env`. Review what you stage. From a trusted Deck checkout, run `./tools/private-check.sh --staged "$HOME/flight-kit"` before sharing. It checks the index for common private data and leaves your files alone.

On the next machine, put your copy in its permanent location first. From Deck, run `./check.sh --flight-kit "$HOME/flight-kit"` to see what is missing. Check each optional list separately. Preview setup again on that machine so you can see which local settings it will preserve.

## Keep what fits

- Remove a package line before setup to skip it and its settings. Keep `zed` and `omazed` together. Removing lines later leaves installed software and settings in place.
- Ghostty and Zed become your launchers. To keep yours, uncomment `--keep-terminal` or `--keep-editor` in [options.list](options.list). Your choices travel with the copy.
- **Super+Ctrl+↑ / ↓** adjusts volume. To keep your existing shortcuts, uncomment `--skip-volume` in `options.list`.
- For notes on one key, [add Logbook](https://github.com/starbayhq/deck/blob/main/config/README.md#keep-notes-on-one-key) after setup.
- To disconnect this copy, run `./uninstall.sh --flight-kit "$HOME/flight-kit"` from Deck. It shows the changes and asks first. Your copy, installed packages and notes stay with you. Removing the Deck theme is separate.
