# Disposable graphical tests

Run these optional checks as an ordinary user with a running systemd user manager. Neither
runs during setup or in the doctor. Each invocation starts a temporary user service in the
caller's slice, so the slice's memory limits still apply. If the service cannot start, the
helper stops before launching a test.

## Limit a test

Choose a budget inside the available host and parent slice limits. Put the options
before `--browser` or `-- COMMAND`. For example, allow twenty seconds for a browser check
or give a Wayland test a minute.

```sh
./tools/run-gui.py --high 512M --max 1G --swap 0 --seconds 20 --browser
./tools/run-gui.py --seconds 60 -- ./my-wayland-test
```

Pass `--high`, `--max` and `--swap` together for a memory budget on the temporary
service, including the display and its workers. Use whole M or G units with the
throttling threshold below the cap. Swap can also be zero. A limit on a separate
foreground scope may leave the GUI service outside that scope.

`--seconds` works independently and accepts 1 to 86400. The worker returns 124
on deadline and tries any requested failure capture while the test is still visible.
Systemd enforces a second deadline five seconds later for cleanup. The browser's
own 25-second timeout remains in force. A forced stop or memory kill can prevent
capture and produce a different exit status.

With either limit, systemd prints a summary including peak memory and swap when
available on standard error. Standard output still belongs to the test.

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

### Test an app that draws with the GPU

Video players, games and some terminals need a display that accepts GPU buffers. Name the
graphics card that should draw it. With two cards, `ls -l /dev/dri/by-path` shows which is
which.

```sh
./tools/run-gui.py --gpu /dev/dri/renderD128 --seconds 60 -- ./my-player-test
```

The display stays hidden and private. Only the drawing moves to the card, so the test shares
its memory and power with your desktop. Sway may print `Failed to get backend DRM FD` for a
full-screen window. That's harmless here. Set another size or scale inside the test, for
example for a 4K screen. Wait for a full-screen window to follow before capturing it.

```sh
swaymsg 'output * mode 3840x2160 scale 1.6'
```

### Exit status and cleanup

The test's exit status passes through. Exit 2 indicates invalid wrapper arguments and 3
indicates a setup or browser failure. When the command finishes or you interrupt the helper,
systemd stops the service's remaining processes, including workers that started a new
session. Concurrent tests have separate services. The helper then removes the private home
under `/tmp`. Save test results outside that directory and keep large build artifacts on disk.

Keep the test in the foreground until its work is done. A separate service started by the
test has its own lifetime. The test runs as you and can still access files and the network.
Use a disposable VM for untrusted code, system changes or a real Omarchy session.

## Keep a screenshot

Screenshots are off by default. Choose a **new** `.png` file in a private directory
you own (mode `0700`), without links. Keep the directory outside the repository.

```sh
shots=$(mktemp -d "$HOME/.cache/deck-shots.XXXXXXXX")
./tools/run-gui.py --screenshot "$shots/click.png" --browser
./tools/run-gui.py --screenshot-on-failure "$shots/error.png" -- ./my-wayland-test
```

`--screenshot` keeps one frame. `--screenshot-on-failure` keeps it only if the test
fails. The browser captures its synthetic page through its private pipe. Wayland
uses `grim` on the private Sway socket just after the test command exits. A window
may already have closed by then. To capture it earlier, put this line in the test
while the window is visible.

```sh
"$DECK_GUI" --checkpoint
```

The most recent checkpoint replaces the automatic frame. The runner writes the
final file with mode `0600` and leaves existing files alone. If the display or
browser has already closed, a frame may be unavailable. A failed command keeps
its exit status even if capture fails. A successful test with a required but
missing screenshot exits 3. Review images locally before sharing and delete them
when finished.
