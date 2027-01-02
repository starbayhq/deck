#!/usr/bin/python3 -IBS
"""Run a trusted foreground Wayland test or check a fresh headless Chromium."""
import base64
import json
import os
import re
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager, suppress
from pathlib import Path

USAGE = """Usage: ./tools/run-gui.py [--high 512M --max 1G --swap 0] [--seconds 30]
                          [--screenshot PNG | --screenshot-on-failure PNG]
                          --browser | [--gpu /dev/dri/renderD128] -- COMMAND [ARG...]
       ./tools/run-gui.py --checkpoint   (inside an opted-in Wayland test)"""
CAPTURE = ("--screenshot", "--screenshot-on-failure")


class Deadline(RuntimeError):
    pass


@contextmanager
def child(argv, env, **options):
    # Reap direct children here. systemd stops any remaining descendants.
    with subprocess.Popen(argv, env=env, start_new_session=True, **options) as proc:
        try:
            yield proc
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=1)
            except subprocess.TimeoutExpired:
                proc.kill()


def wait_for(proc, filename):
    for _ in range(100):
        if filename.is_socket():
            return
        if proc.poll() is not None:
            break
        time.sleep(0.05)
    raise RuntimeError(f"{proc.args[0]} failed to start")


def checkpoint(root):
    # A test may change its environment. Give grim only the connected socket
    # of the compositor that this invocation started, never a display name.
    record = json.loads((root / "display.json").read_text())
    if (not isinstance(record, list) or len(record) != 2 or not isinstance(record[0], str)
            or not re.fullmatch(r"wayland-[0-9]+", record[0])):
        raise RuntimeError("Invalid private display")
    name, pid = record
    with socket.socket(socket.AF_UNIX) as peer:
        peer.settimeout(2)
        peer.connect(str(root / "home" / name))
        owner, uid, _ = struct.unpack("3i", peer.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))
        if (owner != pid or uid != os.getuid() or
                Path(f"/proc/{owner}/cgroup").read_bytes() != Path("/proc/self/cgroup").read_bytes()):
            raise RuntimeError("Refusing a different compositor")
        peer.setblocking(True)
        fd = peer.fileno()
        with tempfile.NamedTemporaryFile(dir=root, delete=False) as image:
            result = subprocess.run(["/usr/bin/grim", "-"], stdin=subprocess.DEVNULL, stdout=image,
                                    env={"WAYLAND_SOCKET": str(fd)}, pass_fds=(fd,), timeout=5)
            if result.returncode:
                raise RuntimeError("Private display capture failed")
            # Replace only our temporary checkpoint, never an external file.
            os.replace(image.name, root / "frame.png")


def desktop(home, env, argv, capture, gpu):
    # No service activation or shared bus. Avoid Sway's default config and autostart.
    bus = home / "bus"
    config = home / "bus.conf"
    config.write_text(f"""<busconfig><type>session</type><listen>unix:path={bus}</listen>
        <policy context="default"><allow send_destination="*"/><allow receive_sender="*"/>
        <allow own="*"/></policy></busconfig>""")
    sway = home / "sway.conf"
    sway.write_text("xwayland disable\nswaybg_command -\noutput * mode 1280x720\n")
    env.update(DBUS_SESSION_BUS_ADDRESS=f"unix:path={bus}", WLR_BACKENDS="headless",
               WLR_RENDERER="pixman", WLR_HEADLESS_OUTPUTS="1", XDG_SESSION_TYPE="wayland")
    command = ["sway", "-c", sway]
    if gpu:
        # Players, games and terminals need a display that accepts GPU buffers.
        env.update(WLR_RENDERER="gles2", WLR_RENDER_DRM_DEVICE=gpu)
        command.append("--unsupported-gpu")  # Sway wants this for NVIDIA's driver.
    with child(["dbus-daemon", "--nofork", "--config-file", config], env, cwd=home) as daemon:
        wait_for(daemon, bus)
        with child(command, env, cwd=home) as compositor:
            ipc = home / f"sway-ipc.{os.getuid()}.{compositor.pid}.sock"
            wait_for(compositor, ipc)
            display = next((p for p in home.glob("wayland-*") if p.is_socket()), None)
            if display is None:
                raise RuntimeError("No private Wayland display")
            env.update(SWAYSOCK=str(ipc), WAYLAND_DISPLAY=display.name)
            root = home.parent
            if capture:
                (root / "display.json").write_text(json.dumps([display.name, compositor.pid]))
                env["DECK_GUI"] = str(Path(__file__).resolve())
            with child(argv, env) as test:
                try:
                    code = test.wait()
                except Deadline:
                    # A hung test may still be visible before we close the display.
                    code = 124
                if capture and (code or capture == "--screenshot") and not (root / "frame.png").exists():
                    # A capture failure must not replace the command's exit status.
                    with suppress(OSError, RuntimeError, ValueError, subprocess.TimeoutExpired):
                        checkpoint(root)
                return code if code >= 0 else 128 - code


def browser(home, env, capture):
    chrome = next((name for name in ("chromium", "google-chrome-stable", "google-chrome")
                   if shutil.which(name, path=env["PATH"])), None)
    if not chrome:
        raise RuntimeError("Install Chromium or Chrome before using --browser")
    # DevTools uses descriptors 3 and 4. No debugging port, server or profile reuse.
    args = ["sh", "-c", 'exec "$@" 3<&0 4>&1 </dev/null >/dev/null', "sh", chrome,
            "--headless", "--remote-debugging-pipe", f"--user-data-dir={home}/browser",
            "--no-first-run", "--no-default-browser-check", "--disable-background-networking",
            "--disable-sync", "--password-store=basic", "--host-resolver-rules=MAP * ~NOTFOUND",
            "--no-proxy-server", "about:blank"]
    with child(args, env, cwd=home, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
               stderr=subprocess.DEVNULL) as proc:
        messages = bytearray()
        session = {}
        sequence = 0

        def send(method, **params):
            nonlocal sequence
            sequence += 1
            request = dict(id=sequence, method=method, params=params, **session)
            proc.stdin.write(json.dumps(request).encode() + b"\0")
            proc.stdin.flush()
            while True:
                while 0 not in messages:
                    data = proc.stdout.read1(65536)
                    if not data:
                        raise RuntimeError("Browser closed its DevTools pipe")
                    messages.extend(data)
                end = messages.index(0)
                answer = json.loads(messages[:end])
                del messages[:end + 1]
                if answer.get("id") == sequence:
                    if "error" in answer:
                        raise RuntimeError(f"Browser failed at {method}")
                    return answer["result"]

        tabs = send("Target.getTargets")["targetInfos"]
        tab = next((item for item in tabs if item["type"] == "page"), None)
        if not tab:
            raise RuntimeError("Browser did not open a page")
        session.update(send("Target.attachToTarget", targetId=tab["targetId"], flatten=True))

        def frame():
            data = send("Page.captureScreenshot", format="png")["data"]
            with (home.parent / "frame.png").open("xb") as out:
                out.write(base64.b64decode(data, validate=True))

        try:
            ready = send("Runtime.evaluate", awaitPromise=True, expression="""
                new Promise(resolve => {
                  const button = document.body.appendChild(document.createElement('button'));
                  button.style.cssText = 'position:fixed;inset:0;width:100%;height:100%';
                  button.textContent = 'Press';
                  button.onclick = event => { if (event.isTrusted) button.textContent = 'Passed' };
                  requestAnimationFrame(() => requestAnimationFrame(() => resolve(true)));
                })""")
            if ready["result"].get("value") is not True:
                raise RuntimeError("Browser failed to render")
            for kind in ("mousePressed", "mouseReleased"):
                send("Input.dispatchMouseEvent", type=kind, x=10, y=10, button="left", clickCount=1)
            response = send("Runtime.evaluate", expression="document.querySelector('button').textContent")
            if response["result"].get("value") != "Passed":
                raise RuntimeError("Browser failed to deliver a trusted click")
        except (OSError, RuntimeError, ValueError):
            if capture:
                signal.alarm(3)  # The render timeout may already have fired.
                with suppress(OSError, RuntimeError, ValueError, KeyError):
                    frame()
            raise
        if capture == "--screenshot":
            frame()
        session.clear()
        send("Browser.close")
        if proc.wait() != 0:
            raise RuntimeError("Browser failed to shut down")
    print("Headless browser rendered two frames and delivered a trusted click.")
    return 0


def interrupt(number, frame):
    if number == signal.SIGALRM:
        raise Deadline("Browser check timed out")
    raise SystemExit(128 + number)


def worker(root):
    # Only the isolated service runs this side. Keep arguments out of the unit
    # description and ExecStart, and acknowledge startup before launching helpers.
    request = root / "request.json"
    argv, seconds, gpu = json.loads(request.read_text())
    request.unlink()
    capture = argv.pop(0) if argv[0] in CAPTURE else None
    for number in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT, signal.SIGALRM):
        signal.signal(number, interrupt)
    home = root / "home"
    home.mkdir(mode=0o700)
    folder = str(home)
    env = dict(PATH="/usr/bin", HOME=folder, XDG_RUNTIME_DIR=folder, TMPDIR=folder,
               LANG="C.UTF-8", DBUS_SYSTEM_BUS_ADDRESS="disabled:", DBUS_SESSION_BUS_ADDRESS="disabled:")
    smoke_timeout = argv == ["--browser"] and (not seconds or seconds > 25)
    signal.alarm(25 if smoke_timeout else seconds)
    try:
        if argv == ["--browser"]:
            return browser(home, env, capture)
        return desktop(home, env, argv[1:], capture, gpu)
    except Deadline:
        if smoke_timeout:
            raise
        print("GUI test timed out", file=sys.stderr)
        return 124
    finally:
        signal.alarm(0)


def isolated(root, argv, properties, seconds, gpu):
    # A transient service, unlike a process group, also collects workers that
    # start a new session. Keep the temporary home until the whole unit stops.
    unit = root.name + ".service"
    request = root / "request.json"
    request.write_text(json.dumps([argv, seconds, gpu]))
    # systemd-run --wait reports the full unit's peak usage on stderr.
    command = ["/usr/bin/systemd-run", "--user", *(properties or ["--quiet"]), "--collect", "--pipe", "--wait",
               "--same-dir", "--slice-inherit", "--expand-environment=no", "--service-type=exec",
               "--property=KillMode=control-group", "--property=TimeoutStopSec=1s", "--unit=" + unit,
               "--description=Deck GUI test", "--", "/usr/bin/env", "-i", "/usr/bin/python3", "-IBS",
               Path(__file__).resolve(), "--worker", root]
    interrupted = 0

    def stop(number, _):
        nonlocal interrupted
        interrupted = number

    for number in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
        signal.signal(number, stop)
    with subprocess.Popen(command, start_new_session=True) as manager:
        while manager.poll() is None:
            # An interrupt can arrive before systemd knows this unit. Only stop
            # a service that has actually picked up this invocation's request.
            if interrupted and not request.exists():
                subprocess.run(["/usr/bin/systemctl", "--user", "stop", unit], stderr=subprocess.DEVNULL)
                break
            with suppress(subprocess.TimeoutExpired):
                manager.wait(timeout=0.1)
    if interrupted:
        return 128 + interrupted
    if request.exists():
        raise RuntimeError("A running systemd user manager with slice inheritance is required")
    return manager.returncode if manager.returncode >= 0 else 128 - manager.returncode


def output(path):
    parent = path.parent
    with suppress(OSError):
        info = parent.lstat()
        if (parent == parent.resolve(strict=True) and parent.is_dir() and info.st_uid == os.getuid()
                and not info.st_mode & 0o077 and path.suffix == ".png" and not os.path.lexists(path)):
            return info
    raise RuntimeError("Choose a new .png file in a private directory you own, without links")


def publish(source, target, directory):
    if (not os.path.samestat(directory, output(target)) or not source.is_file()
            or source.is_symlink() or source.stat().st_nlink != 1):
        raise RuntimeError("Screenshot unavailable")
    # Stage beside the destination, then publish atomically without overwriting.
    with source.open("rb") as data, tempfile.NamedTemporaryFile(dir=target.parent) as tmp:
        if data.read(8) != b"\x89PNG\r\n\x1a\n":
            raise ValueError
        data.seek(0)
        shutil.copyfileobj(data, tmp)
        tmp.flush()
        os.link(tmp.name, target)


def limits(options):
    if not options:
        return [], 0
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lib"))
    from capacity import valid_limits, valid_seconds

    properties = []
    seconds = 0
    if "--seconds" in options:
        value = options.pop("--seconds")
        if not valid_seconds(value):
            raise ValueError
        seconds = int(value)
        # Backstop the worker's deadline even if a helper hangs during cleanup.
        properties.append(f"--property=RuntimeMaxSec={seconds + 5}s")
    if options:
        if not valid_limits(options.get("--high"), options.get("--max"), options.get("--swap")):
            raise ValueError
        properties.extend(["--property=MemoryHigh=" + options["--high"],
                           "--property=MemoryMax=" + options["--max"],
                           "--property=MemorySwapMax=" + options["--swap"]])
    return properties, seconds


def main(argv):
    if argv == ["--checkpoint"] and os.geteuid() != 0:
        unit = Path("/proc/self/cgroup").read_text().strip().rsplit("/", 1)[-1]
        if re.fullmatch(r"deck-gui-[a-z0-9_]+\.service", unit):
            checkpoint(Path("/tmp") / unit.removesuffix(".service"))
            return 0
    if len(argv) == 2 and argv[0] == "--worker" and os.geteuid() != 0:
        root = Path(argv[1])
        if root.parent == Path("/tmp") and root.name.startswith("deck-gui-") and (
                Path("/proc/self/cgroup").read_text().strip().endswith("/" + root.name + ".service")):
            return worker(root)
    if argv == ["--help"]:
        print(USAGE)
        return 0
    options = {}
    while len(argv) >= 2 and argv[0] in (*CAPTURE, "--high", "--max", "--swap", "--seconds", "--gpu"):
        if argv[0] in options:
            break
        flag, value, *argv = argv
        options[flag] = value
    try:
        if argv != ["--browser"] and (len(argv) < 2 or argv[0] != "--" or not argv[1]):
            raise ValueError
        capture = next((k for k in CAPTURE if k in options), None)
        if capture:
            if all(k in options for k in CAPTURE):
                raise ValueError
            filename = options.pop(capture)
        gpu = options.pop("--gpu", None)
        if gpu is not None and (argv == ["--browser"] or not re.fullmatch(r"/dev/dri/renderD[0-9]+", gpu)):
            raise ValueError
        properties, seconds = limits(options)
    except ValueError:
        print(USAGE, file=sys.stderr)
        return 2
    if os.geteuid() == 0:
        raise RuntimeError("Run as an ordinary user")
    if gpu and not os.access(gpu, os.R_OK | os.W_OK):
        raise RuntimeError("No access to that graphics card")
    if capture:
        target = Path(filename).absolute()
        directory = output(target)
        argv = [capture, *argv]
    with tempfile.TemporaryDirectory(prefix="deck-gui-", dir="/tmp") as folder:
        result = isolated(Path(folder), argv, properties, seconds, gpu)
        if capture and (result or capture == "--screenshot"):
            try:
                publish(Path(folder) / "frame.png", target, directory)
            except (OSError, RuntimeError, ValueError):
                print("No screenshot saved. Check the private display and destination.", file=sys.stderr)
                return result or 3
        return result


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (OSError, RuntimeError, ValueError, subprocess.TimeoutExpired) as error:
        print(f"GUI test unavailable: {error}", file=sys.stderr)
        sys.exit(3)
