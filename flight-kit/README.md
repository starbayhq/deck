<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo-dark.svg">
    <img src="assets/logo.svg" width="96" height="96" alt="A parachute shaped like the rising sun carries a parcel over the water.">
  </picture>
</p>

# Make this Flight Kit yours

From [Starbay](https://starbayhq.com) · [GitHub](https://github.com/starbayhq)

This starter sets up Ghostty for the terminal, Zed for code and mpv for video. Use it with [Starbay Deck](https://github.com/starbayhq/deck) or borrow just the files you like for your Bash or Stow setup.

## Start with a copy

Already working in your own copy? [Choose what to keep](#keep-what-fits). Otherwise, run this once from the Deck checkout. If `~/flight-kit` already exists, pick a **new** directory and use it throughout this guide.

```sh
mkdir "$HOME/flight-kit" && cp -R flight-kit/. "$HOME/flight-kit/"
```

## Keep what fits

Edit the lists in your copy before the first preview. In [packages.list](packages.list), put `#` before a package to skip it. In [options.list](options.list), remove `#` before an option to keep an existing shortcut.

| Starter choice | How to change it |
| --- | --- |
| **Super+Enter** opens Ghostty | Uncomment `--keep-terminal` to keep your launcher, or skip `ghostty` to leave out the app and its settings. |
| **Super+Shift+N** opens Zed | Uncomment `--keep-editor` to keep your launcher, or skip both `zed` and `omazed`. Zed needs a Vulkan driver. |
| mpv holds the last frame of a video | Edit [mpv/deck.conf](mpv/deck.conf) or skip `mpv`. |
| **Super+Ctrl+↑ / ↓** adjusts volume | Uncomment `--skip-volume` to leave your shortcuts alone and avoid reloading Hyprland. |

**Already have your own settings for one of these apps?** Leave them where they are. Setup marks them `preserved` and skips the kit's settings for that app.

**Try just the video player.** Leave only `mpv` uncommented in `packages.list` and uncomment `--skip-volume` in `options.list`. Your launchers and volume keys stay as they are.

## Preview and set up

Run this from Deck. The preview shows what would change without installing anything.

```sh
./install.sh --flight-kit "$HOME/flight-kit" --dry-run
```

Look for `pending` changes and `preserved` settings that stay under your control. If Deck flags an invalid entry, check the file and line number in the message. Preview again after any edit.

When the plan looks right, run these from Deck. Setup asks first. Installing missing packages requires sudo.

```sh
./install.sh --flight-kit "$HOME/flight-kit"
./check.sh --flight-kit "$HOME/flight-kit"
```

Keep your copy in place. Deck links the selected app settings directly to it and leaves your current theme selected. For notes on one key, [add Logbook](https://github.com/starbayhq/deck/blob/main/config/README.md#keep-notes-on-one-key) after setup.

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

From Deck, preview the list in your copy.

```sh
list="$HOME/flight-kit/dev/packages.list"
./install.sh --packages "$list" --dry-run
```

If you want those packages, install and check the same list.

```sh
./install.sh --packages "$list"
./check.sh --packages "$list"
```

Sign-in and service setup are separate. To make another group, copy the list, replace the names and pass the new path to `--packages`. Removing a list leaves installed software in place.

## Take your kit to another machine

If you keep your copy in Git, [.gitignore](.gitignore) skips untracked files such as `preview.json`, logs and `.env`. Review what you stage. From a trusted Deck checkout, run `./tools/private-check.sh --staged "$HOME/flight-kit"` before sharing. It checks the index for common private data and leaves your files alone.

On the next machine, put your copy in its permanent location first. From Deck, run `./check.sh --flight-kit "$HOME/flight-kit"` to see what is missing. Check each optional list separately. Preview setup again on that machine so you can see which local settings it will preserve.

## Disconnect your copy

Removing a package line later leaves installed software and settings in place. To see what Deck can undo, run this from Deck.

```sh
./uninstall.sh --flight-kit "$HOME/flight-kit" --dry-run
```

To continue, run the same command without `--dry-run`. It asks first. Your copy, installed packages and notes stay with you. Removing the Deck theme is separate.
