# Rehearse a Flight Kit in a guest

## Quick offline check

This optional test checks a complete install and removal of one setting in a clean Omarchy guest. Run from a trusted Deck checkout on x86-64 Linux with KVM, QEMU, OVMF and the [read-only stock image](release.md#repeat-the-public-vm-trial). Check that 2 GiB of guest RAM plus QEMU overhead is available. Use a disk-backed user cache with room for a disposable overlay. No downloads or host elevation are needed.

```sh
./tests/vm.sh --rehearse /path/to/stock.qcow2
```

The default fixture uses the public starter's [mpv settings](../flight-kit/mpv/deck.conf). To test your own version, review the file for private data first and pass `--mpv /absolute/path/to/mpv/deck.conf`. Use a single ordinary file without links. This copies just its bytes alongside the [public export](../tools/release-files). The runner never exports your home, Git history or kit scripts. Both boots have no network adapter or shared filesystem.

The [guest test](../tests/rehearse-guest.bash) creates a minimal kit with only mpv, already installed on the pinned image. It checks the preview against an explicit list of expected actions before passing its plan ID to the installer. A second approved install must make zero changes. After a cold boot on the same overlay it verifies the link and include again, checks the undo plan and compares the restored files and package list against their starting state. The guest never launches mpv or evaluates the supplied preferences.

The runner removes its private working directory on exit. A failure leaves the host settings and original disk untouched. Success covers only the rehearsed scope. Use the [full public VM trial](release.md#repeat-the-public-vm-trial) separately for package installation, updates and graphical tests. That trial requires a network connection.

## Full Flight Kit

Use the same stock image and tools. Allow 8 GiB of guest RAM plus overhead, four virtual CPUs and disk space under `$XDG_CACHE_HOME` (normally `~/.cache`). The first two boots require access to public mirrors and downloads. Run from Deck with a trusted kit and a reviewed list.

```sh
./tests/vm.sh --full "$image" --flight-kit "$kit" --files "$kit/tests/rehearse-files"
```

List one relative file per line, including `packages.list`, any `options.list` and the settings required by that selection. Use letters, numbers, slashes, dots, underscores and hyphens. Blank lines and lines starting with `#` are ignored. The [staging helper](../tests/prepare-kit.sh) takes a snapshot of the listed working files, including uncommitted edits. It refuses duplicates, directory entries, links, traversal and Git metadata. Review every file. Keep credentials, private addresses, backups and live home directories out.

1. The guest updates Omarchy, then boots again to install the public release and cache repository packages. Of the kit inputs, only parsed package names reach these boots.
2. With the network adapter removed, the guest receives the snapshot. Deck checks the requested packages and applies the previewed kit plan. Missing packages must install from cache.
3. After another cold boot, both scopes must verify and applying the plans again must make no changes.
4. A final offline boot tests removal of the kit settings and public setup. Installed packages stay on the disposable overlay, which is discarded.

To test personal steps, explicitly list `tests/verify-kit.bash`. The [guest driver](../tests/vm-guest.bash) runs it with Bash as the guest desktop user from the kit root on each disconnected boot. The first argument is `kit` after setup, `verify` after the repeat checks or `undo` before removal. The second is the guest Deck directory. Return a nonzero status on failure. Only include code you trust. The host never runs the kit's test script.

## Rehearse a verified backup

Use a reviewed [source archive](recovery-archive.md) and its independently saved digest. The list path is relative to the archived kit. Review the archived list and guest script first. Archived Deck code runs on the networked preparation boot.

```sh
./tests/vm.sh --recover "$image" --archive "$archive" --sha256 "$sha" --files tests/rehearse-files
```

The current verifier extracts into private temporary storage. The same five boots use the archived Deck release, package list and selected kit files. Only the host's trusted test driver and staging tools run on the host. A passing result confirms the rehearsed scopes. Personal data, sign-ins and any files outside the list still require separate checks.

Append `--record-rehearsal` to save a private receipt after all five boots and the final disk check succeed. It replaces the last receipt at `${XDG_STATE_HOME:-$HOME/.local/state}/starbay-deck/doctor/rehearsal.json` with the UTC time, verified archive digest and SHA-256 of the reviewed file list. A failed trial leaves the previous receipt in place. Keep the original digest separately. Use the [freshness report](recovery-archive.md#how-recent-is-the-backup) to compare the receipt with a verified archive.
