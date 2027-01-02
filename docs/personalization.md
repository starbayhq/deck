# Bring your own settings

Already have working dotfiles? Keep them. Run `./install.sh --only dawn --dry-run` for Dawn alone, or `./install.sh --packages flight-kit/packages.list --dry-run` for the apps without any settings. There is no need to move a checkout, convert it to a new format or give Deck a path to it.

Starting fresh? [Copy the starter Flight Kit](../flight-kit/README.md). The copy belongs to you. Keep it somewhere permanent and edit the [native files](../config/README.md) there. Future versions of Deck leave your copy alone.

## Choose who owns each file

To mix existing settings with a starter copy, set up your own files first. Link single files or whole folders, as Stow does by default, or keep ordinary copies as chezmoi and yadm do. From Deck, preview the starter with `./install.sh --flight-kit "$HOME/flight-kit" --dry-run`. The package check still runs for apps in the copied list. A `preserved` action leaves an existing setting in control.

| Existing file | Behavior |
| --- | --- |
| `~/.config/omarchy/themes/starship-dawn` | Deck can verify your active checkout or installed copy if the colors match and a wallpaper is active. Current copies include three illustrations. Run `setup-wallpapers` from the Dawn checkout to add the three Omarchy images. It never switches to your copy or takes it over. |
| `~/.config/ghostty/config` | Your own file keeps control of all settings and includes. It can be a link, part of a linked folder or a customized ordinary file. The kit skips its terminal files. To use them instead, move yours aside and preview again. Omarchy's original file doesn't count as customized, even with another font or text size. |
| `~/.config/ghostty/config.user` | A personal size in an existing stock configuration with one final personal include wins. If the kit is already linked, the report shows both its source and the personal override. |
| `~/.config/xdg-terminals.list` | A customized regular file stays yours when `omarchy default terminal` confirms Ghostty. Use `--keep-terminal` for a different launcher, a link or a Hyprland-specific preference. |
| `~/.config/mpv/mpv.conf` | Your own file keeps control of playback, whether it is a link, part of a linked folder or an ordinary file. Setup skips both player files. To use the kit's instead, move yours aside and preview again. |
| `~/.config/zed/global_settings.json` | An existing file keeps control of diffs and panels. A fresh setup links this path to `zed/settings.json` in your copy. |
| `~/.config/zed/settings.json` | An existing local file keeps control even if there is no global file. Setup skips the kit's editor files and theme hook. On a fresh setup this file sets the font and Omazed theme. Later edits are preserved. |
| `~/.config/hypr/bindings.lua` | A readable link, or a file in a linked folder, controls the shortcuts. Setup never executes that file, reloads it or promises those keys work. An ordinary file with your own shortcuts stops setup until you uncomment `--skip-volume`. |

[Zed loads global settings before local ones](https://github.com/zed-industries/zed/blob/main/crates/settings/src/settings_store.rs). With only an existing global file, setup checks for a JSON object without `theme` or `buffer_font_family` before adding local settings. Comments, trailing commas and competing values need review. Earlier single-file installations keep their layout until removal.

Setup reads through your links but never writes through them. If a linked folder lacks the file in the table, setup would have to add one to your checkout. It stops, names the link and says how to continue. Leave that app out, or make the folder real and link the files inside it with `stow --no-folding`. The same goes for Dawn and the plugins if `~/.config/omarchy` is a link. A broken link also needs review. A change to the personal file or its resolved location can invalidate a pending approval. Preview again after an edit.

## If you installed the apps first

Use `./check.sh --flight-kit "$HOME/flight-kit"` to find the links in use. To add a personal Ghostty override, link just `config.user` if that path is free. Press **Ctrl+Shift+Comma** in Ghostty to reload, then check the size. The JSON report can show both a present `ghostty` link and a preserved `ghostty_user` file. Edit the latter to change the size.

For paths already in use, such as Zed's global file, preview disconnecting the kit **before** handing them to Stow. Keep the original kit in place while any links still depend on it. Review [what removal keeps](installation.md#interruptions-and-removal). Once the overlapping paths are free, link only the selected Stow packages, then preview the kit again. For example, from a personal checkout with `stow/mpv` and `stow/zed`, inspect the proposed links first.

```sh
stow --simulate --verbose --no-folding -d stow -t "$HOME" mpv zed
```

After review, repeat without `--simulate`. Existing scripts may back up and replace files. Compare any conflicts and keep the copy you want before proceeding. Do not force Stow to adopt or overwrite a kit link.

After linking, run `./check.sh --flight-kit "$HOME/flight-kit"` and review `./uninstall.sh --flight-kit "$HOME/flight-kit" --dry-run`. For an earlier combined installation omit `--flight-kit`. A linked player config can still depend on `deck.conf`, so undo keeps that pair. Replacing the bindings file protects related notes settings. A later Ghostty override stays active.

If you moved a whole folder into your checkout and linked it, undo keeps its record and names that link. Move the link aside, run undo again and put the link back. Your files stay as they are. A `deck.conf` that moved along still leads to your kit, so keep the kit or take out the line that loads it.

## Keep local Git work

If you manage a Flight Kit or project with Git, a fresh clone can leave work behind. For a trusted, complete checkout, set `project` to its root and `vault` to an encrypted backup directory outside the checkout. Use absolute paths. Pause edits, review `git status` locally and stop on conflicts. This saves the current commit and its history, plus staged and unstaged changes to tracked files.

```bash
(
  set -eu
  umask 077
  export GIT_ALLOW_PROTOCOL='' GIT_NO_LAZY_FETCH=1
  cd "${project:?}"
  [[ -z $(git ls-files --unmerged) && $vault == /* ]]
  backup=$(mktemp -d "${vault:?}/git.XXXXXXXX")
  git bundle create "$backup/commits.bundle" HEAD
  git bundle verify "$backup/commits.bundle" >/dev/null
  diff=(git diff --binary --default-prefix --no-color --no-ext-diff --no-textconv)
  "${diff[@]}" --cached HEAD -- >"$backup/staged.patch"
  "${diff[@]}" -- >"$backup/working.patch"
  (cd "$backup" && sha256sum commits.bundle staged.patch working.patch > SHA256SUMS)
  printf '%s\n' "$backup"
)
```

Keep the printed directory private and back it up off the machine. Save untracked and ignored files, other branches, stashes, submodules and Git LFS content separately.

On the replacement, set `project` to the reviewed clone, `backup` to that trusted directory and `to` to an unused path for a separate worktree. Check for shared history before creating the `recovered` branch. Leave the current branch, edits and live links in place.

```bash
(
  set -euo pipefail
  umask 077
  export GIT_ALLOW_PROTOCOL='' GIT_NO_LAZY_FETCH=1
  [[ $to == /* && ! -e $to && ! -L $to && $(realpath -m -- "$to") == "$to" && $backup == /* ]]
  (cd "$backup" && sha256sum commits.bundle staged.patch working.patch | cmp - SHA256SUMS)
  cd "${project:?}"
  bundle="$backup/commits.bundle"
  git bundle verify "$bundle"
  saved=$(git bundle unbundle "$bundle" HEAD | awk '$2=="HEAD"{print $1}')
  git merge-base HEAD "${saved:?}" >/dev/null
  git worktree add -b recovered "$to" "$saved"
  git -C "$to" apply --allow-empty --whitespace=nowarn --index "$backup/staged.patch"
  git -C "$to" apply --allow-empty --whitespace=nowarn "$backup/working.patch"
)
```

Review the recovered history and both diffs in `to`. If a step fails, inspect what already exists before resuming. For older backups made with `git bundle create … HEAD` alone, review the bundle's source and use just the bundle, history and worktree steps.

## Move to a new computer

Your Flight Kit holds the app list and the settings Deck links. Everything else stays behind unless you save it. Before you let go of the old computer, copy these somewhere else and open each copy once.

- Your Flight Kit folder, or its Git repository with [work you haven't pushed](#keep-local-git-work).
- Files of your own that Deck only added to or left alone, such as `~/.config/hypr/bindings.lua`, `~/.config/ghostty/config.user` and `~/.config/zed/settings.json`.
- Your notes, if they are on that computer, and any other [private folder](#restore-a-private-folder).
- The address of each [private web app](#add-a-private-web-app), in a password manager. Deck never puts it in your kit.
- What you need to sign in to your accounts without the old computer.

Leave out `~/.local/state/starbay-deck` and `~/.local/state/starbay-flight-kit`. They describe what Deck changed on the old computer, and the new one makes its own.

On the new computer, start from a fresh Omarchy login. [Clone Deck](../README.md#try-deck) and run `./install.sh`. Turn on the plugins you used before by name, for example with `./enable.sh hatchway comet`. Put your kit in the folder where it will stay, look through its lists and preview it from Deck.

```sh
./install.sh --flight-kit "$HOME/flight-kit" --dry-run
./install.sh --flight-kit "$HOME/flight-kit"
./check.sh --flight-kit "$HOME/flight-kit"
```

Zed needs a [Vulkan driver](installation.md#what-the-starter-changes) for the new graphics card first. Set up the kit before you copy your own lines back into `bindings.lua` and Zed's `settings.json`. Deck adds its shortcuts only to Omarchy's original file and skips the kit's Zed settings if you already have your own. Later edits stay. Then add your web apps and notes, sign in to your accounts, restart and run both checks again.

To hand this to an agent, say what to restore and where it should stop. For example, "Set up Deck and my Flight Kit from `~/flight-kit`. Show me each preview first, keep the files that are already here, and stop before account sign-ins."

## Restore a private folder

For a dedicated folder such as notes or local project uploads, stop writers first. Use only a trusted backup. Set `from` to the absolute source path and `to` to a new folder in an existing private directory you own. Check both locations locally. If the destination already exists, keep it and choose another location.

This optional Bash step copies regular files and folders, preserves modification times and compares the contents before publishing. It rejects links and never merges directories.

```bash
(
  set -eu
  umask 077
  [[ -d $from && $from != / && $(realpath -e -- "$from") == "$from" ]]
  [[ ! -e $to && ! -L $to && $to != "$from/"* && $(realpath -m -- "$to") == "$to" ]]
  special=$(find "$from" ! -type d ! -type f -printf x -quit)
  [[ -z $special && -O ${to%/*} ]]
  cd -P -- "${to%/*}"
  stage=$(mktemp -d .restore.XXXXXXXX)
  trap 'rm -rf -- "$stage"' EXIT
  cp -R --preserve=timestamps -- "$from" "$stage/data"
  diff -qr --no-dereference -- "$from" "$stage/data" >/dev/null
  mv -T --no-copy --update=none-fail -- "$stage/data" "${to##*/}"
)
```

After an interruption, inspect both locations before retrying. To compare an existing copy without changing it, run `diff -qr --no-dereference -- "$from" "$to" >/dev/null`. Exit 0 means matching contents. Keep filenames and diagnostics private.

## Add a private web app

For a home dashboard or internal site, keep the address on your workstation. Pick a name and run these commands from Deck. Previewing needs only the name. Applying prompts for the address without echoing it.

```sh
./tools/webapp.sh "Home Dashboard" --json
./tools/webapp.sh "Home Dashboard" --apply
./tools/webapp.sh "Home Dashboard" --undo
```

Use a plain HTTP or HTTPS address. Leave out passwords, access tokens and invitation links. Omarchy receives the address as a process argument and saves it in the local launcher. Deck creates the launcher with owner-only permissions and the `user-home` icon. Setup makes no request to the site. Press **Super+Space** and search for the name.

An agent can supply a single address on standard input from a trusted local source. Keep it out of chat, command history and Git. Every command accepts `--json`. Check `ready` and `status`. An existing personal launcher returns `preserved`. A duplicate apply returns `present` without reading another address. A conflict or failed check exits with code 3.

The helper records a checksum under `~/.local/state/starbay-webapps`. After previewing undo, add `--apply` to remove just the unchanged launcher and its checksum. Local edits stop removal. Your icons and browser data stay in place. This helper runs separately from Deck setup and removal.

## What we tested on Omarchy 4.6.1

The disposable guest used cached packages, software Vulkan and the public archives. The user's running session and personal repository stayed untouched.

- **Dawn alone.** Two changes prepared and selected the theme. The package inventory, Foot and Plain launchers, bindings, Ghostty config, plugin list and shell settings stayed the same. A separate linked Dawn checkout needed manual selection, then passed verification and removal without any writes.
- **Copied starter.** With the packages already installed, the starter applied 12 changes. Editing the copy changed Ghostty to 14 pt, mpv to a 60% cap and Zed's project panel to the right. Moving it back worked with the editor open. The volume keys changed the guest audio from 100% to 95% and back.
- **Personal launcher and dock.** A kit with Ghostty, mpv and a notes plugin kept a commented terminal list. After changing the dock through Omarchy, verification passed and a second setup made no changes. Moving the dock after an undo preview invalidated the approval. With a fresh preview, removal kept the dock settings and the original terminal list byte for byte.
- **Independent recovery.** We tried both setup orders and removed each first in separate runs. Removing Dawn returned to Tokyo Night with the Flight Kit working. Removing Flight Kit first left Dawn active. A theme-generated Omazed palette passed verification, while a manual edit protected the editor group. The three edited source files and a saved note retained their checksums. Both checks and no-change reruns passed after reboot.
- **Package edit.** Adding `tree` proposed just that package. An unattended attempt returned `waiting` without sudo authorization. After a separate Omarchy install from a signed cache, a new preview needed no changes. Removal reported the retained package.
- **Agent request.** An agent created a copy in an empty home and changed four files for 14 pt Ghostty, a right-hand Zed panel, `tree` and the three opt-outs. In the guest, that configuration kept Foot, Plain and all the original bindings. The linked settings worked and disconnecting the kit preserved the copy.
- **Existing Stow checkout.** In a temporary home, all 18 files from copies of the owner's seven Stow packages retained their links and contents across kit setup, repeat setup and removal. Package and plugin inventories were simulated. No private scripts ran.
- **Switching to personal settings.** In a guest, a 17 pt override added after setup survived disconnecting the first kit. A second copy used six stand-in Stow files for Ghostty, mpv, Zed, Bash and Hyprland, with Foot and Plain retained. We changed the size to 16 pt, added `input.conf` with Stow and requested `lsof`. The preview listed only that package. The unattended command stopped for sudo and Omarchy installed the signed package separately. Both checks and no-change reruns passed after reboot. Removing Dawn and disconnecting the kit preserved all six links, file checksums and the package. A linked main Ghostty config and a local-only Zed setup also passed a no-change trial.

Run `./tests/flight-kit.sh`, `./tests/personalization.sh`, `./tests/linked-folders.sh` and `./tests/shortcuts.sh` for repeatable tests with synthetic data. See the [live mirror trial](release.md#guest-results). A full rebuild including the owner's other applications, accounts and hardware remains open.
