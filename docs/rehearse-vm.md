# Rehearse a Flight Kit offline

This optional test checks a complete install and removal of one setting in a clean Omarchy guest. Run from a trusted Deck checkout on x86-64 Linux with KVM, QEMU, OVMF and the [read-only stock image](release.md#repeat-the-public-vm-trial). Check that 2 GiB of guest RAM plus QEMU overhead is available. Use a disk-backed user cache with room for a disposable overlay. No downloads or host elevation are needed.

```sh
./tests/vm.sh --rehearse /path/to/stock.qcow2
```

The default fixture uses the public starter's [mpv settings](../flight-kit/mpv/deck.conf). To test your own version, review the file for private data first and pass `--mpv /absolute/path/to/mpv/deck.conf`. Use a single ordinary file without links. This copies just its bytes alongside the [public export](../tools/release-files). The runner never exports your home, Git history or kit scripts. Both boots have no network adapter or shared filesystem.

The [guest test](../tests/rehearse-guest.bash) creates a minimal kit with only mpv, already installed on the pinned image. It checks the preview against an explicit list of expected actions before passing its plan ID to the installer. A second approved install must make zero changes. After a cold boot on the same overlay it verifies the link and include again, checks the undo plan and compares the restored files and package list against their starting state. The guest never launches mpv or evaluates the supplied preferences.

The runner removes its private working directory on exit. A failure leaves the host settings and original disk untouched. Success covers only the rehearsed scope. Use the [full public VM trial](release.md#repeat-the-public-vm-trial) separately for package installation, updates and graphical tests. That trial requires a network connection.
