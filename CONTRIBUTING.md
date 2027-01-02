# Contributing to Starbay Deck

Start with [the release walkthrough](docs/release.md#the-release-walkthrough). Describe the task someone can accomplish after your change, the exact files it touches and how to undo it. Try the native Omarchy option first. Keep portable preferences in the [starter](flight-kit/) and personal choices in your own copy.

## Change one part

For a group of optional apps, follow the [starter developer list](flight-kit/dev/packages.list). Deck reads only the file given to `--packages`. Keep package validation, preview and installation together in [lib/packages.sh](lib/packages.sh).

For a Git plugin, update the ordered `plugins` list, commit pin and description in [lib/plugins.sh](lib/plugins.sh). The default selection, help, destination and undo order use that list. Check the plugin's own install and removal commands. Keep any special activation and verification in [enable.sh](enable.sh). Before retiring a plugin, test recovery with a record from the previous release.

## Check your work

Run these from Deck as an ordinary user. The [release checklist](docs/release.md) explains the guest trials.

```sh
./tests/release.sh
./tests/curation.sh
./tests/installer.sh
./tests/plugins.sh
./tests/plugins.sh --online
./tests/flight-kit.sh
./tests/personalization.sh
./tests/linked-folders.sh
./tests/recovery.sh
./tests/project.sh
./tests/git-work.sh
./tests/workspace.sh
./tests/update-impact.sh
./tests/jobs.sh
./tests/recovery-archive.sh
./tests/vm-inputs.sh
./tests/doctor.sh
./tests/readiness.sh
./tests/incidents.sh
./tests/maintenance.sh
./tests/run-gui.sh
./tests/run-scratch.sh
./tests/run-limited.sh
./tests/copied-config.sh
./tests/private-check.sh
./tests/shortcuts.sh
./tests/sunrise.sh
./tests/theme-add.sh
./tests/webapp.sh
./tests/mpv-window.sh
./tests/appearance.sh --online
```

Run `git diff --check` in a Git checkout. Report failures and skips with your Omarchy version. The appearance test downloads the pinned Dawn archive. The plugin test uses a temporary home to check the published plugins, Systems desktop, Sunrise and Afterglow. Leave out `--online` to use stand-ins. The optional [video test](docs/workstation.md#floating-video) uses a headless compositor. Add a file to [the release list](tools/release-files) only after reviewing it for public distribution.

For a short offline install and recovery test, use the [two-boot rehearsal](docs/rehearse-vm.md). The [GUI tests](docs/isolated-gui.md) use a temporary home. The [scratch test](docs/doctor.md#disk-backed-scratch-space) creates a private directory in the user cache. Missing optional dependencies produce skips.

Use a disposable Omarchy guest for real installs, upgrades and removal. Run `./tests/workstation.sh` only in a guest with the starter launchers and volume shortcuts. Press the keys, try an edit, rerun setup and verify recovery. Keep private paths, raw previews and full-photo captures of Flight 14 Dawn and Tree Tops out of contributions. For screenshots, use [Dawn’s three illustrations](docs/appearance.md#the-six-wallpapers) or the public domain print *The Great Wave off Kanagawa*.
