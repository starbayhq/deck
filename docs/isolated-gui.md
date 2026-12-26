# Disposable graphical tests

Run these optional checks as an ordinary user. Neither runs during setup or in the doctor.

## Check browser rendering and input

```sh
./tools/run-gui.py --browser
```

This opens an installed Chromium or Google Chrome headlessly with a fresh profile. It puts
a button on a blank page, waits for two animation frames and checks that the page received a
trusted mouse click. It uses private DevTools pipes, opens no debugging port and needs no
website, login, network connection, project or Sway session. It disables background networking
and sets a 25-second timeout. If this fails, check the local browser installation and available
memory before debugging the application.

## Run a Wayland test

```sh
./tools/run-gui.py -- swaymsg -t get_outputs
```

This requires Sway and dbus-daemon. Replace the example command with a trusted foreground
test. It runs in the current directory with a clean environment, `PATH=/usr/bin`, a private
1280×720 software display, its own clipboard and pointer, and a separate session bus without
service activation. Xwayland and access to the system bus through the environment are disabled.
Use an explicit executable path for tools outside `/usr/bin`. Use a native Wayland backend.

The test's exit status passes through. Exit 2 indicates invalid wrapper arguments and 3
indicates a setup or browser failure. On exit or interruption the helper stops its process
groups and removes its private temporary home under `/tmp`. Save test results outside that
directory and keep large build artifacts on disk.

Use foreground programs only. A process that detaches into another session may survive cleanup.
The test runs as you and can still access files and the network. Use a disposable VM for
untrusted code, system changes or a real Omarchy session.
