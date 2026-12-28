# Install Deck and make it yours

Start with Omarchy in a virtual machine you can throw away. Run the commands from the Deck checkout as the signed-in workstation owner, with the standard user directories. Use a Hyprland session for theme and shortcut changes.

## Start with a preview

```sh
./install.sh --dry-run
./install.sh
./check.sh
```

On a fresh workstation these commands select Starship Dawn, add Afterglow to the picker and install [four plugins](#the-four-plugins), [Systems desktop](#systems-desktop) and [Bash Sunrise](appearance.md#show-the-sunrise-in-bash) turned off. Setup keeps other themes, apps, launchers and services. Put any intentional removals in a separate step in your own Flight Kit. See the [handbook](handbook.md) for the distinction between skipping, undoing and removing. Review the pending changes before confirming in a terminal. Answer `y` or `yes` to apply. Anything else changes nothing. Conflicts stop setup before any writes.

Deck verifies the [pinned theme](https://github.com/starbayhq/starship-dawn/tree/f640aa744b57667e842487a472ab64191bc01fba) before running its wallpaper helper. Dawn includes three illustrations. The helper copies three more wallpapers from `omarchy-themes-backgrounds`. Deck then asks Omarchy to switch themes. This changes the wallpaper, retints running apps, reloads terminals and runs existing theme hooks. Check your hooks first. If you edit or rename one after the preview, even through a link, Deck asks for a new review. If it can't read one, it won't switch themes. Omarchy can use elevated privileges for browser and splash colors. Deck suppresses Herdr theme propagation for this switch.

If you already own a working copy of Dawn, the full default setup keeps your active theme. You can choose Afterglow or another theme and still check for new Deck apps. For an explicit `--only dawn` setup, select your own Dawn in Omarchy first.

## The four plugins

Setup clones [Hatchway](https://github.com/starbayhq/hatchway), [Dockside](https://github.com/starbayhq/dockside) and [Comet](https://github.com/starbayhq/comet) over HTTPS into `~/.config/omarchy/plugins`, each at a commit we reviewed. Deck builds the Systems widget from a verified source archive without running the installer that would enable it. All four stay off until you turn them on. A plugin that is on runs inside Omarchy's shell, without a sandbox.

```sh
./enable.sh                  # See which ones are on
./enable.sh all              # Turn on all installed Deck plugins
./enable.sh hatchway comet   # Or just the ones you name
```

The command says what changes and asks before it turns anything on. In a script, add `--yes`. If something goes wrong, fix what it names and run the same command again. If it says that Hatchway can't save anything yet, run `omarchy restart shell`.

| Plugin | What turning it on does |
| --- | --- |
| Hatchway | Adds the `hatchway` command to `~/.local/bin` and opens with **Ctrl+Alt+Space**. The key is in a new `~/.config/hypr/hatchway.lua`, which your `hyprland.lua` then loads. From then on Hatchway keeps what you copy for a week. |
| Dockside | Shows a dock. Its own dialog asks what to do with Omarchy's dock. |
| Systems | Adds the system monitor to the bar. The desktop launcher stays separate. |
| Comet | Changes your cursor and adds the `comet` command to `~/.local/bin`. |

The command looks for links of yours first. If `~/.local/bin/hatchway`, `~/.local/bin/comet` or `~/.local/bin` itself leads somewhere else, it leaves that plugin off and says what to do. A command that is already set up there is fine. It does the same for Comet if `~/.local/share/icons` is a link. If your Hyprland settings are linked, for example with Stow, it turns Hatchway on and prints what to add for the key.

| I want to… | Do this |
| --- | --- |
| Leave the plugins out | Run `./install.sh --only dawn`. Deck remembers the choice. |
| Add them to an earlier Deck setup | Preview `./install.sh --only all --dry-run`. Drop `--dry-run` to follow the defaults on future installs. An explicit list such as `--only dawn,afterglow,systems` stays fixed. |
| Turn one off | Run `omarchy plugin disable starbay.comet`, or the same with `starbay.hatchway`, `starbay.systems` or `starbay.dockside`. Its command and key stay. If Dockside hid Omarchy's dock, first set **Omarchy dock** back to **Visible** in its settings. |
| Remove one completely | Run `./uninstall.sh --dry-run`. For each plugin you turned on, it names the steps for your setup and warns you if you have edits to save first. Those steps turn the plugin off and remove its command, its key and its folder. |
| Update a Git plugin | Run `omarchy plugin update starbay.comet`, then `omarchy restart shell` to load it. Deck accepts the newer version and never updates a plugin itself. |
| Update Systems | Use [its own updater](#update-systems). `omarchy plugin update` only works for the other three. |

A new default setup follows Deck’s selection on each reviewed run. Older saved lists still apply until you select `--only all`. Nothing updates in the background.

`./check.sh --only all --json` reports a known revision difference in `actions[].drift` with the `installed` and `pinned` commits. It compares local Git checkouts and unchanged archives with a saved revision. Older archives may have no revision to compare. A personal fork or newer release can differ intentionally. The check stays offline and leaves your choices in place.

If you already have one of them, whatever its folder is called, Deck keeps your copy and leaves it on or off as it is. A plugin you removed stays removed. If your `shell.json` still turns on a plugin that isn't installed, Deck leaves that plugin out, because it would start at once.

## Systems desktop

The `systems` widget and `systems-desktop` package work independently. Run `./enable.sh systems` for the bar. To add the app to your launcher, first check that `./check.sh --json` reports the desktop package as `present`, then run the included Systems installer.

```sh
app="$HOME/.local/share/deck/systems-desktop"
/usr/bin/python3 -IBS "$app/tools/desktop.py" "$app/starbay.systems"
```

Open **Systems** from the launcher. If you already have a launcher, Deck leaves it alone. Deck undo removes the unchanged package and keeps a separately activated app. To remove the app, follow [Systems’ own guide](https://github.com/starbayhq/systems/blob/main/INSTALL.md#stop-using-systems).

### Update Systems

Deck installs Systems once. After you update your Deck folder, `./check.sh` can say that the installed version differs from Deck’s, but `./install.sh` leaves your copy as it is. To update it, build the latest Systems outside the Deck folder and use its own updater.

```sh
git clone https://github.com/starbayhq/systems.git
cd systems
/usr/bin/python3 -IBS tools/package.py "$PWD/starbay.systems"
/usr/bin/python3 -IBS tools/widget.py --update "$PWD/starbay.systems"
omarchy restart shell
```

The widget stays on or off as it was. If you also use the desktop app, update it from the same folder, then close and reopen it.

```sh
/usr/bin/python3 -IBS tools/desktop.py "$PWD/starbay.systems"
```

This gets the latest Systems, which can be newer than the version we reviewed for Deck. For the next update, start again with a fresh clone.

From then on Deck treats the widget as your own copy, so its check says `preserved` and undo leaves it in place. To finish undo, turn Systems off with `omarchy plugin disable starbay.systems`, move `~/.config/omarchy/plugins/starbay.systems` somewhere safe and run `./uninstall.sh` again. The updater’s backup stays in a hidden `.systems-*` folder beside the plugins. Delete it once you no longer want to go back.

## Second theme and greeting

To choose the second theme, run `omarchy theme set starship-afterglow`. Switch away before undo. The [Sunrise logo and startup greeting](appearance.md#show-the-sunrise-in-bash) have separate switches. Neither changes the active theme.

## Optional Flight Kit

Your kit can use any current Omarchy theme. To start one, choose a **new** directory. If it already exists, leave it alone and inspect it before doing anything else.

```sh
mkdir "$HOME/flight-kit" && cp -R flight-kit/. "$HOME/flight-kit/"
```

Review your copy. Keep the folder in place while apps use it. [The starter guide](../flight-kit/README.md) explains each file. Setup reads the lists as data and links native preferences to your copy. New installs reject the starter inside Deck so future changes to that template cannot silently alter your preferences. Only use settings you trust. Apps can execute commands through their own configuration.

Write one entry per line in `packages.list` and `options.list`. Deck ignores surrounding spaces, tabs, blank lines and lines starting with `#`. Both Unix and Windows line endings work. If a name appears twice, the package error points to both lines. Even a change to spacing needs a fresh preview.

```sh
./install.sh --flight-kit "$HOME/flight-kit" --dry-run
./install.sh --flight-kit "$HOME/flight-kit"
./check.sh --flight-kit "$HOME/flight-kit"
```

| To customize your first setup | What to change in your copy |
| --- | --- |
| Leave out Zed | Remove `zed` and `omazed` from `packages.list`. |
| Keep both launchers | Uncomment `--keep-terminal` and `--keep-editor` in `options.list`. |
| Leave all shortcuts alone | Uncomment `--skip-volume`. |
| Add another repository package | Add its name on a line in `packages.list`, then preview again. |

The same three opt-outs work on the command line. For notes, [add Logbook](../config/README.md#keep-notes-on-one-key) after setup. Choose the shortcut set on first setup. To change it later, undo the kit and set it up again. Setup only adds to Omarchy's original files, so restore any you edited first. For shortcuts, `omarchy refresh config hypr/bindings.lua` does that and keeps a backup. Omarchy ships no `mpv.conf`, so move yours aside and copy your lines back afterwards. You can also [add a single shortcut yourself](../config/README.md#check-the-deck-shortcuts). Removing a package line does not reverse earlier changes.

A run that applies changes saves its command-line choices for later checks and repeat runs. A no-change run saves nothing. Use `options.list` for choices that should persist in the copy. Each preview reads the current lists.

If a requested package or dependency conflicts with an installed build, Deck names the pair and stops before sudo. To keep your current build, remove the competing request from your copy and preview again. The check uses local pacman metadata, `expac` and `vercmp` from Omarchy. It catches declared conflicts in either direction. Pacman still makes the final transaction checks.

When guided setup links the starter's Ghostty file, it shows [a first edit](../README.md#make-your-first-edit) in the terminal. You choose whether to open the file. A personal `config.user` or a customized Ghostty file suppresses the suggestion. The guide stays out of previews and repeated runs. [Find more edits](../config/README.md).

### What the starter changes

- **Packages.** Setup uses local pacman metadata to list missing packages and dependencies. Installation uses the configured mirrors, sudo and normal package hooks. Zed needs a Vulkan driver first. In a virtual machine, run `omarchy pkg add vulkan-swrast`. On hardware, install the one for your GPU. Omazed's package suggests running `omazed setup`. You can skip it, because Deck sets up the same theme hook and palette. If you do run it, Omazed adds a font hook of its own, which undo leaves alone. A palette and theme hook you already had from Omazed stay yours.
- **Ghostty and Zed.** The kit links terminal settings and Zed's global settings. Local editor settings supply the Omarchy font and Omazed theme. A packaged generator and theme hook refresh the palette. The starter sets **Super+Enter** and **Super+Shift+N** launchers and leaves file associations alone. Setup opens neither app.
- **mpv and volume.** The player holds the last frame and caps floating video size. Setup checks the active keymap before adding **Super+Ctrl+↑ / ↓** to stock bindings and reloading Hyprland. New volume bindings work across Hyprland submaps, including launchers. A conflicting chord in another submap blocks setup. A [personal link](personalization.md) stays in charge.

Setup verifies each public source archive against the [reviewed SHA-256 digests](../lib/archives.sh). For a guest without network access, pass `--archives DIR` to preview and apply with `dawn.tar.gz` from the [pinned GitHub source archive](https://codeload.github.com/starbayhq/starship-dawn/tar.gz/f640aa744b57667e842487a472ab64191bc01fba). Dawn’s smaller offline install archive omits the wallpaper helper. Add `afterglow.tar.gz` and `systems.tar.gz` from the codeload paths in that file. Both Systems parts use the same archive. Put `hatchway.bundle`, `dockside.bundle` and `comet.bundle` beside it, or add `--only dawn`. To make one, run `git bundle create comet.bundle main` in an up-to-date clone. Packages must already be installed or available in pacman's cache.

## Install a separate package list

For tools you only need on some workstations, keep a separate file with one repository package name per line. Package groups and virtual names are refused, because Deck could not verify them afterwards. Blank lines and lines beginning with `#` are fine. From Deck, preview your file, confirm the transaction and check it again.

```bash
list="$HOME/flight-kit/dev/packages.list"
./install.sh --packages "$list" --dry-run
./install.sh --packages "$list"
./check.sh --packages "$list"
```

Use `--packages` on its own. Even if you list an app like Ghostty, Deck skips its settings, launchers, themes and shortcuts. It leaves both saved selections untouched. Normal package hooks still run. Removing a line leaves installed software in place. There is no package uninstall through Deck.

## Agents and scripts

Ask an agent to create a copy or edit [your kit](../flight-kit/AGENTS.md) in plain language. File edits do not require installation. For a setup request, choose one scope. For Dawn and the plugins use `args=()`. For the kit use the following example from Deck.

```bash
args=(--flight-kit "$HOME/flight-kit")
preview=$(./install.sh "${args[@]}" --dry-run --json)
jq . <<<"$preview"
```

Keep the JSON private. Diffs can contain personal settings. Check the exit code, `ready` and every action. For a kit, `flight_kit` is the directory, `source` identifies an editable linked file when applicable and `target` shows where the app reads it. Check `preserved` actions for skipped preferences. A plan ID identifies the review. Apply only after the owner has authorized the scope.

```bash
id=$(jq -er 'select(.ready) | .plan_id' <<<"$preview")
./install.sh "${args[@]}" --yes --expect-plan "$id" --json
./check.sh "${args[@]}" --json
```

The installer rechecks the plan under a lock. It also checks the kit after package installation and before creating links. If you edit a reviewed setting during a download, packages can already be installed when setup returns `stale`. Review a fresh preview before continuing.

JSON goes to stdout and progress goes to stderr. `actions` describes the current state and `changes` lists the work performed. A repeat run should return `applied: false` and an empty `changes` list. Failure can return just a `status` and `message`. Undo covers one scope. If the other one still has records, `also_recorded` holds the arguments that preview its removal.

For a separate list, set `args=(--packages "$list")` before previewing. Verify `selection` is `packages` and `package_list` matches the resolved file path. The reviewed plan covers the path and contents. A change during installation can return `stale` after packages have been installed.

For either package scope, `packages.requested` lists the names in file order. `packages.missing` lists the ones still absent, even if a prerequisite blocks installation. Both arrays exclude extra dependencies. Review the package action for transaction details. A check can return `ready: true` and exit 1 when work is still pending.

If Zed needs a driver, the waiting package action reports `reason: "missing-provider"` and `requires: "vulkan-driver"`. Choose a provider for the actual hardware and preview again. A pending package action includes `elevation.required` and `elevation.interactive`, an argument list for installing the missing packages in an owner terminal if needed. Review the transaction before running it. After a manual install or a partial transaction, repeat the same preview and use its new plan ID. A completed package action needs no elevation.

Exit 2 with `status: "other-kit"` means a different Flight Kit path owns the recorded settings. This can happen when checking a restored copy on a machine already in use, or after moving the kit. The message names the recorded path. Return to that kit for inspection. If you moved it, preview undo with the old path, even if a link is there now. Then set up the kit from its new place. Keep the existing links and recovery records intact.

For a fully configured kit, `ghostty_font_size` reports the point size in Ghostty's settings when available. A running Ghostty uses it after a reload with **Ctrl+Shift+Comma**. The field is absent from previews and when the size cannot be verified. A personal include may override the linked file. If shortcut inspection fails after virtual keyboard input, press a key on the workstation keyboard and repeat the preview. Keep the original shortcuts until the active layout can be checked.

| Exit | Meaning |
| --- | --- |
| 0 | Preview available, work verified, nothing pending, or a person declined the prompt |
| 1 | A read-only check found pending work |
| 2 | Check the arguments, environment or inputs |
| 3 | A conflict, missing prerequisite or failed verification needs attention |
| 4 | The plan changed or another apply holds the lock |

Other command failures can propagate their own exit codes. An agent uses `sudo -n` for the package transaction. On `waiting` resolve the named prerequisite before another preview. Never pass credentials to Deck.

## Interruptions and removal

If interrupted, preview the same selection again. Already verified files stay in place. If a change is there but its record isn't finished, the preview lists it once more and applying it only finishes the record.

Setup is not a lock. Change your theme, default apps or any of these files whenever you like, then keep using the kit. Checks mark a file you changed as `preserved`, or `present` if Deck's lines in it still work. A deleted file needs an undo first. If Deck or Omarchy later recommends something else, your working setup stays as it is.

Keep the owner-only recovery records in `~/.local/state/starbay-deck` and `~/.local/state/starbay-flight-kit`. They hold per-file records and original copies.

Let notes finish saving. Preview just the scope you want to undo.

```sh
./uninstall.sh --dry-run
./uninstall.sh --flight-kit "$HOME/flight-kit" --dry-run
```

Remove `--dry-run` from the one you want. It shows the same changes and asks before undoing them. Agents add `--json` to that preview, then use its own authorized `--yes --expect-plan "$undo_id" --json` with the same scope.

Removing Dawn restores the original theme if Dawn is still active. A later choice stays in place. Undo also removes the plugins that are turned off. It keeps one that is on, whose command or key is still there, or that holds anything of yours, such as an edit, a commit or a worktree. The preview says how to finish. Disconnecting a kit removes unchanged links the installer created and restores original files and permissions. Your kit, installed packages, app data and notes stay with you. Removal reports packages from proposed transactions that are still installed.

Undo takes out Deck's own lines from your Ghostty config, `mpv.conf` and shortcuts, and keeps everything you added around them. If those lines were changed or something else still needs them, the file, its related settings and their backups are marked `preserved`. The preview says how to finish. Another edited file is kept the same way. A different default app or theme you picked later simply stays.

A personal config that loads `deck.conf` keeps that file. Start relative `include` paths in `mpv.conf` with `~~/` so Deck can check them. mpv looks for a bare name in whatever folder you start it from. A `config.user` added after Ghostty setup keeps its include. One you had before setup goes back to how it was. [See the personalization trials](personalization.md) for details.

Zed adds settings of its own as you use it. While Deck's theme and font are unchanged, undo removes only those two and keeps the rest. If you changed either one or added comments, the related Zed files stay for your review. If you set up the kit again later, what is left in `~/.config/zed/settings.json` stays in control. To use the kit's settings, move that file aside and preview again.

The kit's Omazed hook regenerates `~/.config/zed/themes/omazed.json` on a theme change. If you edited that palette, Deck won't switch themes while any of your theme hooks mentions Omazed, whatever its name. Undo keeps Dawn for the same reason. Without edits of yours, the same message means that Omazed was updated or removed since it wrote the file. Pick your theme again, or move the file aside. Save your edits separately and review the hook before switching themes in Omarchy.

**Earlier installations.** Existing recovery records under `~/.local/state/starbase-deck` or `~/.local/state/starbase-flight-kit` still work in place. No migration command is needed. If both old and new directories for the same scope contain records, setup stops so you can check both sets of backups. Review plain `./check.sh` and `./uninstall.sh --dry-run` for the earlier combined setup. The earlier `--only` choices remain available for targeted trials. They use that original history and install copies. A Flight Kit uses its own history and links.

## Trial results

Two offline Omarchy 4.6.1 guests used cached packages, software Vulkan, Ghostty 1.4.0, Zed 1.30.2, Omazed 2.3.0 and mpv 0.42.0. We exercised terminal approval and cancellation, both launcher opt-outs, a theme round trip, a terminated write and resume, and restoration with an edited mpv config. The original Ghostty config, bindings, shell settings and MIME associations matched their prior checksums. A 14 pt override and sample note survived.

The unattended trial stopped on missing sudo authorization. A temporary grant limited to the exact package command in the disposable guest let all 16 actions complete. The grant was removed before the no-op rerun. Deck itself never changes sudo policy.

The [v0.1 rehearsal](release.md#guest-results) adds live downloads and an update within Omarchy 4.6.1. A later trial covers [an update between Omarchy releases](release.md#omarchy-update-with-deck-in-use). A new user's first session and physical hardware remain open.
