#!/usr/bin/python3 -IBS
"""Run a trusted foreground Wayland test or check a fresh headless Chromium."""
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager, suppress
from pathlib import Path

USAGE = "Usage: ./tools/run-gui.py --browser | -- COMMAND [ARG...]"


@contextmanager
def child(argv, env, **options):
    # A dedicated process group lets us stop foreground helpers and their workers.
    with subprocess.Popen(argv, env=env, start_new_session=True, **options) as proc:
        try:
            yield proc
        finally:
            with suppress(ProcessLookupError):
                os.killpg(proc.pid, signal.SIGTERM)
            with suppress(subprocess.TimeoutExpired):
                proc.wait(timeout=1)
            with suppress(ProcessLookupError):
                os.killpg(proc.pid, signal.SIGKILL)


def wait_for(proc, filename):
    for _ in range(100):
        if filename.is_socket():
            return
        if proc.poll() is not None:
            break
        time.sleep(0.05)
    raise RuntimeError(f"{proc.args[0]} failed to start")


def desktop(home, env, argv):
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
    with child(["dbus-daemon", "--nofork", "--config-file", config], env, cwd=home) as daemon:
        wait_for(daemon, bus)
        with child(["sway", "-c", sway], env, cwd=home) as compositor:
            ipc = home / f"sway-ipc.{os.getuid()}.{compositor.pid}.sock"
            wait_for(compositor, ipc)
            display = next((p for p in home.glob("wayland-*") if p.is_socket()), None)
            if display is None:
                raise RuntimeError("No private Wayland display")
            env.update(SWAYSOCK=str(ipc), WAYLAND_DISPLAY=display.name)
            with child(argv, env) as test:
                code = test.wait()
                return code if code >= 0 else 128 - code


def browser(home, env):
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
        session.clear()
        send("Browser.close")
        if proc.wait() != 0:
            raise RuntimeError("Browser failed to shut down")
    print("Headless browser rendered two frames and delivered a trusted click.")
    return 0


def interrupt(number, frame):
    if number == signal.SIGALRM:
        raise RuntimeError("Browser check timed out")
    raise SystemExit(128 + number)


def main(argv):
    if argv == ["--help"]:
        print(USAGE)
        return 0
    if argv != ["--browser"] and (len(argv) < 2 or argv[0] != "--" or not argv[1]):
        print(USAGE, file=sys.stderr)
        return 2
    if os.geteuid() == 0:
        raise RuntimeError("Run as an ordinary user")
    for number in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT, signal.SIGALRM):
        signal.signal(number, interrupt)
    with tempfile.TemporaryDirectory(prefix="deck-gui-", dir="/tmp") as folder:
        env = dict(PATH="/usr/bin", HOME=folder, XDG_RUNTIME_DIR=folder, TMPDIR=folder,
                   LANG="C.UTF-8", DBUS_SYSTEM_BUS_ADDRESS="disabled:", DBUS_SESSION_BUS_ADDRESS="disabled:")
        if argv == ["--browser"]:
            signal.alarm(25)
            try:
                return browser(Path(folder), env)
            finally:
                signal.alarm(0)
        return desktop(Path(folder), env, argv[1:])


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (OSError, RuntimeError, ValueError) as error:
        print(f"GUI test unavailable: {error}", file=sys.stderr)
        sys.exit(3)
