# Release Starbay Deck v0.1

**In testing.** The [preview notes](v0.1.md) cover what works in a guest. The first trials below transferred a local export because the public repository was still empty. Setup has since been repeated from a [public clone](#public-clone-trial). Watching a first-time user is still open.

## What we know

The [appearance](appearance.md), [workstation](workstation.md), [installer](installation.md) and [personalization](personalization.md) trials cover Omarchy 4.6.1 guests with cached packages. They include both setup orders, reboot, a second run with no changes and independent removal. The mixed guest used stand-in files.

A separate rebuild used a local Deck export and a personal kit in a clean 4.6.1 guest. The package report identified 17 missing requests out of 18 while Zed was waiting for a Vulkan driver. After selecting a suitable guest driver, both Dawn and the kit installed from live sources. Following an offline reboot, both approved reruns made no changes and Ghostty picked up a live size edit. This tests the personal setup path. Account access, physical hardware and the public newcomer walkthrough remain open.

## 1. Prepare the candidate

- [x] Record the tested snapshot, image, architecture and package versions. Use a sample project and no personal accounts. Preserve the clean image for repeat trials.
- [x] Review the candidate tree and screenshots. Exclude historical briefs, local captures, the detailed personal inventory and all Git metadata.
- [x] Include the [MIT License](../LICENSE) and [credits](../README.md#credits-and-license). The license leaves out the photographs in screenshots.
- [x] Run the [contributor checks](../CONTRIBUTING.md#check-your-work) from the unpacked candidate. Run `git diff --check` in the source checkout. Record failures and skips.

The [exporter](../tools/export-release.sh) uses the current working files, including uncommitted edits. Review [every listed path](../tools/release-files) and its contents. A file list cannot detect private text added to a public file. Use a new directory for each candidate.

```sh
trial=$(mktemp -d)
./tools/export-release.sh >"$trial/deck.tar.gz" &&
  tar -xzf "$trial/deck.tar.gz" -C "$trial" &&
  sha256sum "$trial/deck.tar.gz" &&
  cd "$trial/starbay-deck"
```

Record the archive checksum with the test results. The public repository starts with a single commit of the reviewed export. Never push earlier development history, branches or tags there.

## 2. Rehearse setup and recovery

Use [the installation guide](installation.md) for previews, approval and removal. Compare the package list, launchers, shortcuts, file associations, user links and edited files before and after each run.

### The release walkthrough

Start from a fresh Omarchy login with public sources only. Use a sample project and no personal accounts. Record what worked, what needed manual intervention and what was missing.

1. Preview and run setup. Verify that Dawn is active, that `./enable.sh` lists all four plugins as off, that Afterglow is in the picker, that Bash and Fastfetch are unchanged, and that the package set, launchers and shortcuts did not change. Copy the public starter, review the separate Flight Kit preview, apply it and sign back in.
2. Recognize the wallpaper, borders and typography. Check readability on a notebook-sized display.
3. Launch a terminal and editor with familiar shortcuts. Make a change and read a diff.
4. Move between workspaces, discover shortcuts and adjust volume without dedicated media keys.
5. [Add Logbook's Quick Log](../config/README.md#keep-notes-on-one-key). Write a line, hide the window and show it from another workspace.
6. Open a local video in mpv and verify that unrelated file associations are intact.
7. Change the theme in Omarchy, verify that the apps follow it, then switch back.
8. Run `./enable.sh all`. Open Hatchway with Ctrl+Alt+Space, answer Dockside's question and look at the new cursor. Open the Systems bar widget. Verify that [adding its desktop launcher](installation.md#systems-desktop) is a separate choice. Turn the widget off again.
9. Recheck, rerun and edit a setting in the copy. Undo Deck. Verify that Flight Kit still works. Disconnect Flight Kit and confirm the edited files and notes survive.

### Repeat the public VM trial

On an x86-64 KVM host, use QEMU with user networking, OVMF and a read-only copy of [Omarchy 4.6.1 build 544](https://nightly.omarchy.org/stable/4.6.1/544/omarchy-4.6.1.qcow2). Verify the [published checksum](https://nightly.omarchy.org/stable/4.6.1/544/omarchy-4.6.1.qcow2.sha256). Review the working tree and [export list](../tools/release-files) first. Allow 8 GiB of guest memory and space for the overlay under `TMPDIR`.

```sh
./tests/vm.sh --run /path/to/omarchy-4.6.1.qcow2
```

The [runner](../tests/vm.sh) checks the pinned image digest and creates a disposable disk. It transfers the public export on a read-only drive, with no host directory or forwarded port. Set `OVMF_DIR` or `QEMU_DATA_DIR` if firmware or QEMU data lives outside the Arch defaults. Run as an ordinary user. The runner discards the temporary disks and logs on exit.

The [guest script](../tests/vm-guest.bash) updates Omarchy, boots again, installs Dawn, the plugins and a copy of the starter, then boots without a network adapter. There it turns the plugins on and removes them. The first two boots need package mirrors and HTTPS downloads. In the guest, the update process has temporary sudo access in a private mount namespace. The installer gets a separate grant restricted to the package command. Software graphics and monitor settings apply only to this VM.

To test an Omarchy update with Deck already in use, run the other order.

```sh
./tests/vm.sh --update /path/to/omarchy-4.6.1.qcow2
```

It installs Deck and the starter on 4.6.1, turns on all four plugins, runs `omarchy update` and boots without a network adapter. The plugins must still run before it repeats the same checks and removals. It fails if the update didn’t bring a newer Omarchy.

Check the log for the font edit, restored colors, mapped windows, video playback, offline reruns and independent undo. The virtual sound device is silent. Use the [walkthrough](#the-release-walkthrough) to check actual keystrokes, note editing, visual quality and hardware separately.

| Trial | Passing result |
| --- | --- |
| Fresh Omarchy, no kit | The first wallpaper and six-image rotation work. Four plugins are installed and turned off. Afterglow is unselected. No Systems launcher or Bash greeting is active. Apps, launchers and shortcuts stay unchanged. `./check.sh` passes without a personal checkout. |
| Public starter | Copy the kit and install missing packages from the configured mirrors. Sign back in. Complete all nine walkthrough steps. In the reference session, run `./tests/workstation.sh` and press the keys. |
| Agent and customized home | Ask an agent to [prepare a copy](../README.md#ask-your-agent) while retaining the launchers and keys. Check its diff and JSON preview. An edit after review invalidates approval. An occupied shortcut or broken link stops setup before writes. After resolving it, apply a newly authorized plan. Personal overrides remain visible. |
| Omarchy update | On the customized guest, save a note and change a linked setting. Record the starting versions, use Omarchy’s own update workflow, reboot and record the resulting versions. Verify Dawn and the kit separately. A repeat setup makes no changes and requests no credentials. |
| Recovery | Rehearse interruption and resume, then remove Deck first. Repeat from a snapshot with the kit removed first. The other installation still works. Edited files, links, notes and unrelated defaults survive. The report identifies packages left installed. |

## Guest results

22 December 2026 · [Omarchy 4.6.1 build 544](https://nightly.omarchy.org/stable/4.6.1/544/omarchy-4.6.1.qcow2.sha256) · x86-64 · QEMU, 1280 × 800. The original image was read-only. Each run used a separate disk overlay. The package cache started empty. The [walkthrough](#the-release-walkthrough) used a sample Git project and a synthetic video.

| Trial | Observed result |
| --- | --- |
| Dawn | The pinned HTTPS download passed verification. The first image was Flight 14 Dawn. Six advances returned to it. Installed packages, launchers, bindings, shell settings and MIME defaults matched the baseline. |
| Starter | The guest needed a Vulkan driver. We installed `vulkan-swrast` separately. The agent stopped for sudo. A temporary guest grant limited to the reviewed package command allowed ten packages to download from the configured mirrors. We removed the grant after the transaction. Ghostty 1.4.0-2, Zed 1.30.2-1 and Omazed 2.3.0-1 joined the existing mpv 1:0.42.0-3. |
| Approval | Editing Ghostty during the download returned `stale` with packages installed and settings untouched. A fresh preview allowed setup to finish. A changed Zed palette blocked Dawn removal. Catppuccin Latte generated light editor colors and the kit verified after the round trip. |
| Session | The workstation check passed with notes off and on in separate runs. After reboot we launched Ghostty and Zed with the keys, checked a Git diff, found the shortcuts, lowered and raised volume and reopened a note on another workspace. Ghostty read 12, 14 and 12 pt without reinstalling. See [virtual GPU limits](v0.1.md#running-in-a-virtual-machine) for the Zed warning and mpv playback workaround. |
| Agent | An agent prepared a separate copy from the README request. A later edit invalidated the preview. A broken mpv link blocked setup before writes. After resolving it, an authorized plan installed `tree` 2.3.2-1 and linked the right-hand Zed panel. Foot, Plain and the original bindings remained. A linked 17 pt personal override took precedence over 14 pt in the copy and survived removal. |
| Update | `omarchy update -y` upgraded 17 packages within 4.6.1, including Omazed 2.3.1-1 and backgrounds 2026.12.21-1. We booted the new kernel from the guest's updated boot image, moving from 7.3.6-17 to 7.3.10-4. Both checks passed, both repeats made zero changes without credentials and the note and edited kit matched their checksums. |
| Recovery | We removed each scope first from the same post-update snapshot. The remaining scope verified. Both orders restored Tokyo Night, launchers, bindings, shell settings and MIME defaults, retained the note and kit and reported packages left installed. Separately, terminating setup just after the Ghostty link left 13 pending actions. A new review resumed all 13. |

### First edit rehearsal

Two more guests used the same image and a guided terminal install. A separate agent reading the exported README had trouble telling which parts produced the screenshot and which file to edit. The README now names both steps and points to the copy. This was a rehearsal. The newcomer trial below is still open.

- At 1280 × 800 the package list scrolled out of view before confirmation. The installer now repeats the sudo and launcher changes at the prompt. Unresolved prerequisites appear after the diffs.
- After simulated typing, Wayland briefly reported a layout without arrow keys. Setup stopped. Pressing a key on the guest keyboard and repeating the preview restored shortcut inspection.
- The first-edit command opened the linked file in Zed. We stayed in restricted mode, saved 14 pt, opened a new Ghostty window and restored 12 pt. Both the terminal check and JSON reflected the edit. With a personal 17 pt override the installer identified the controlling file and omitted the exercise.

### Public clone trial

23 December 2026 · the same image, booted without updating it, with an empty package cache and a guided terminal install. We cloned the public repository and followed the README.

- Declining the first preview changed nothing. Dawn installed without adding packages. The kit preview stopped for a Vulkan driver, then installed after `vulkan-swrast`. Both checks passed after a reboot and the shortcuts opened Ghostty and Zed. Notes and video were left to the VM rehearsal.
- Saving a new font size changed nothing, even in a new window. Ghostty runs as one process and needs a reload. The instructions now say to press Ctrl+Shift+Comma.
- Opening Zed twice made it save a setting of its own. Undo then treated the file as edited and left Deck's theme behind. Undo now removes only Deck's theme and font from that file.

We repeated the trial from a clone of the corrected version before publishing it. The open window went from 12 to 14 pt and back in 16 scripted seconds. Both removals finished with nothing preserved. The files, launchers and shortcuts we compared matched the untouched machine, apart from the one line Zed had added to its own settings.

### Later edits

23 December 2026 · the same image and terminal install, from a clone of the next version. We wanted to know what happens once someone starts using the setup.

- The launchers and volume keys worked right after setup, without signing out.
- We added the shortcut from [the guide](../config/README.md#add-one-shortcut-of-your-own), a line in `mpv.conf` and another theme, then ran `omazed setup` as its package suggests. Earlier versions refused to install anything more after edits like these. Both checks now pass and adding `tree` previewed as one change.
- Both removals finished with nothing preserved for review. They kept the theme, the shortcut and the mpv line. The files we compared otherwise matched the untouched machine, apart from the font hook that `omazed setup` adds and default cities that Omarchy's clock widget saved in `shell.json`.
- In a second guest we removed a notes plugin with `omarchy plugin remove`, changed what a volume key does and loaded `deck.conf` through another mpv file. The kit still passed its check. Undo kept `deck.conf` while mpv needed it. After we followed the advice in the preview, it finished.
- The scripted VM rehearsal now makes the same edits before its reboot and offline checks.
- Someone who already used Omazed could not connect a kit, because setup refused a palette it had no record of. Setup now leaves a palette alone if Omazed would write it again or a theme hook updates it. The scripted rehearsal connects and removes a kit beside an existing Omazed setup, then checks that its hook and palette are unchanged.

### Omarchy 4.6.2

24 December 2026 · the same image, updated from 4.6.1 to 4.6.2 with `omarchy update` before setup, on kernel 7.3.10-6.

- The [scripted VM rehearsal](#repeat-the-public-vm-trial) passed. Dawn installed without package changes. The sample note, the font edit and the later edits survived an offline reboot, and both repeat runs changed nothing.
- Ghostty and Zed opened, the sample video played and both removals kept the edited copy. A kit also connected and disconnected beside an existing Omazed setup.
- The rehearsal now prints the Omarchy version at each boot. Pressed keys, visual quality and hardware still need a person. Updating Omarchy between releases with Deck already installed was [tested later](#omarchy-update-with-deck-in-use).

### Plugins

25 December 2026 · setup now installs Hatchway, Dockside and Comet and leaves them turned off. The trials above installed Dawn without them.

- The [scripted VM rehearsal](#repeat-the-public-vm-trial) passed on the same image, updated from 4.6.1 to 4.6.3 before setup, on kernel 7.3.10-6.
- The three plugins arrived at their pinned commits and stayed off after a reboot. Omarchy's plugin command updated Comet from the commit before its pin, and Deck's check still passed.
- `./enable.sh all` turned them on at their pinned commits. Hyprland listed Hatchway's shortcut and Comet answered. Deck's removal preview kept all three. Their own removal commands then took out the commands, the shortcut and the plugins. An existing `.comet` folder beside the cursors stayed, and so did the link when `hyprland.lua` was one.
- With `--online`, the [plugin test](../tests/plugins.sh) clones the three real plugins at their pinned commits into a temporary home, checks that they are off and undoes the setup.
- Without it, the test uses stand-ins for the plugins and for Omarchy's plugin command. It covers turning them on, repeat runs, an interrupted setup and undo. Removal keeps a plugin that you turned on, edited, forked or committed to, including one you change while Deck is removing it.
- Pressing the key, using the dock and seeing the cursor need a real session.

### Full defaults

26 December 2026 · Fresh, offline Omarchy 4.6.3-1 guests used a local export and the pinned archives and Git bundles. `--only all` selected Dawn and installed Afterglow, Sunrise, both Systems packages, Hatchway, Dockside and Comet. All four plugins stayed off. Bash, Fastfetch and the package list were unchanged. No Systems launcher appeared.

A repeat install made no changes. Undo passed before activation. In separate trials, `./enable.sh all` turned on all four plugins and the removal preview protected them. We removed Hatchway, Dockside and Comet and disabled Systems before undoing Deck. These runs covered the base selection only, in one boot per guest.

### Updated plugins

28 December 2026 · Hatchway moved to 0.1.18, and Dockside and Systems to newer commits.

- The [scripted VM rehearsal](#repeat-the-public-vm-trial) passed on the same image, updated from 4.6.1 to 4.6.3 before setup, on kernel 7.3.11-1. It installed the full selection over the network, then the starter.
- All four plugins were off after setup and after an offline reboot. The later edits survived, and both repeat runs changed nothing.
- `./enable.sh all` turned on all four. Hyprland listed Hatchway's shortcut and Comet answered. After the plugins' own removal steps, both undos finished and kept the edited copy.
- Nobody pressed the key, answered Dockside's question or looked at the desktop. The rehearsal doesn't add the Systems launcher, turn on the Bash greeting or switch to Afterglow.

### Omarchy update with Deck in use

28 December 2026 · the same image and installer files as in [Updated plugins](#updated-plugins). This time Deck, the starter and all four plugins were in use on 4.6.1 before `omarchy update` brought 4.6.3 and kernel 7.3.11-1.

- The new [`--update` trial](#repeat-the-public-vm-trial) passed. After the update and an offline reboot, Omarchy listed all four plugins as on, Hatchway and Comet answered and Hatchway kept its key. The font edit and later edits survived, and both repeat runs changed nothing.
- After the plugins' own removal steps, both undos finished and kept the edited copy.
- One run of the normal rehearsal stopped after `omarchy plugin update` had updated Comet, because the shell took more than the two seconds Omarchy allows for a reload. The trial now accepts that delay, checks the update and restarts the shell. The normal rehearsal then passed.
- In a separate guest and a temporary home we followed the steps to [update Systems](installation.md#update-systems) from Deck’s earlier version. The widget stayed on and in the bar. Undo finished after we moved the widget aside. Nobody opened its panel.

### Existing dotfiles

2 January 2027 · Setup now keeps your settings when their folder is a link, and keeps customized Ghostty and mpv files.

- The [scripted VM rehearsal](#repeat-the-public-vm-trial) passed on the same image, updated from 4.6.1 to 4.6.3 before setup, on kernel 7.3.11-2. Setup, an offline reboot, two repeat runs without changes and both undos finished. The edited copy and later edits survived. The archive's SHA-256 was `2862e4b9361a8fc6de4022901acfd9c998b068885ad2f9835702ed91ebbad916`.
- The guest had no linked folders. [`./tests/linked-folders.sh`](../tests/linked-folders.sh) covers those in temporary homes with GNU Stow 2.4.1, for Ghostty, mpv, Zed and Hyprland. It links them before and after setup, changes them after a preview and finishes undo.
- Nobody with dotfiles of their own has tried it yet.

Reproduce the installer fingerprint from the exported folder with Bash. It excludes documentation, screenshots and tests.

```sh
export LC_ALL=C
sha256sum check.sh install.sh uninstall.sh lib/*.sh config/hypr/* themes/*.sh flight-kit/{options.list,packages.list,*/*} | sha256sum
# Update and recovery    3f4c5e05b96b9913df2b908d94fe1e616f5b83a84bd642c29e2bf8e09451e7a5
# Guided first edit      0e1919ee91f590e3069da7eceadc75b41892a9cde6f0affe617191d4cdd112af
# Published preview      f9574da389627c32d1acb2fe00d1dadc3517b268f3c5ded68a907f343a37f4ae
# First edit and undo    52ee975cc42d409864a9c97f2957a571b67061018d2c3425a770a46bc5affe7c
# Later edits            e4361eae074185d26137659f7e7ff9ff227661a6887adcf74c2da4275131a508
# Existing Omazed        1ab1d15f76b1fa1e1a9cf9e3a06cdfdb7fc65ab7c6aec0cd5efd4f440d980f60
# Omarchy 4.6.2          494f0647a7aa8f9f34ed2391963f0aa274562785cc8fc5847aed63ad56ef909d
# Plugins, 4.6.3         e57ccc18324f9adf9b1421fd57e93eb7f915bf1b73aa13a4f33436cf1ec9c84f
# Full defaults, 4.6.3   bbaece3e8387932559f5e2c2c35ff6d34badc33ff4999fb205ab8bb2e1bf9be1
# Personal themes, 4.6.3 58638f91d7df74e1522618d9638d020149e4a6fe85db45c7fc4f9075513a8d13
# Updated plugins, 4.6.3 d405c661c1fe0f24dbf484655bf7d732d803bf68f47b1bb4fae7f63c58fa825b
# Existing dotfiles      129a6a0e5f55af3c9522e60d0fe15ce3c0d1f5e47b198c683faa7a0277b520ad
sha256sum enable.sh
# Plugins, 4.6.3         7dde2c1e1958dbbdf3b3bcfdee492d0980db4b52ebfe2f84148a50ed4d358211
# Full defaults, 4.6.3   fa59e51e6d01c03767cbc4f7c95aefa89a12a9c1dba6a4726a626200745f62ea
# Updated plugins, 4.6.3 cf9f6659f90eeea6573b61e066529c4ec677455913431b96a1bd9c8b3c223101
```

## 3. Publish the preview

For each trial record the revision, versions, setup choices, outcome, manual intervention and remaining limits. Keep local diffs and raw JSON private. Repeat affected trials after fixes.

Hold release if a public workflow needs a private checkout, a change exceeds its approval, or a personal edit is lost. A skipped or untested configuration stays outside the stated support range.

- [x] Prepare [preview notes](v0.1.md) with tested versions, known limits, update guidance and both removal paths. Include a [contributor guide](../CONTRIBUTING.md) and checks.
- [x] Review notebook, wide and notes screenshots for private content and credit Omarchy, Dawn and the [asset sources](appearance.md#sources). Keep full-photo captures local.
- [x] Publish the reviewed export to [starbayhq/deck](https://github.com/starbayhq/deck) once the contributor checks and the VM trial pass on the same archive. Keep the README's testing notice.
- [x] In a fresh guest, clone the public repository and repeat setup, the checks and both removals from the README alone.

## 4. Watch a first session

Follow [the session script](first-session.md). It has what to prepare, what to say, what to watch for and what counts as a pass. The participant starts with a fresh login and the public README, and gets a goal without any command or file pointed out. Keep names and session recordings out of the report.

- [ ] Give a newcomer the public README and observe the first five minutes without coaching. Record what they want to keep, where they hesitate and which step needs a better explanation.
- [ ] Time the first edit. Can they find the Ghostty size, change 12 pt to 14 pt, confirm the result and undo it in under a minute without rerunning setup?
- [ ] Ask someone with dotfiles of their own, ideally with folders linked by Stow, to follow [Keep your dotfiles](../README.md#keep-your-dotfiles). Record each `preserved` or `conflict` row they don't understand. Compare their checkout before and after setup and undo.
- [ ] Check a physical notebook before claiming hardware support. Record display scale, readability, battery controls and volume keys. Check floating video on mixed-scale displays before claiming that configuration.
- [ ] Tag v0.1 after the newcomer session and recovery checks pass. Repeat affected trials after fixes.
