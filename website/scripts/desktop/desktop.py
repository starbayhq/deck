"""The desktop in the pictures, seen from inside. Started by run.sh."""

from pathlib import Path
import json
import re
import subprocess
import sys
import time

sys.path.insert(0, "/home/out/parts/comet/tests/desktop")
from pointer import Pointer

HOME, OUT = Path.home(), Path("/home/out")
scene, W, H = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])


def sh(command):
    done = subprocess.run(["bash", "-c", command], capture_output=True, text=True, timeout=15)
    assert not done.returncode, f"{command}: {done.stdout}{done.stderr}"
    return done.stdout.strip()


def until(what, seconds=20):
    end = time.monotonic() + seconds
    while not (value := what()):
        assert time.monotonic() < end, "gave up waiting"
        time.sleep(0.05)
    return value


def put(path, text):
    file = HOME / path
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(text)


def windows(): return json.loads(sh("hyprctl -j clients"))
def dispatch(what): sh(f"hyprctl dispatch 'hl.dsp.{what}'")
def answers(): return subprocess.run(["omarchy-shell", "shell", "ping"], capture_output=True).returncode == 0


def run(command, workspace=1, **rules):
    before = len(windows())
    rules = "".join(f", {name} = {value}" for name, value in rules.items())
    dispatch(f'exec_cmd("{command}", {{ workspace = "{workspace} silent"{rules} }})')
    until(lambda: len(windows()) > before)


def go(workspace):
    dispatch(f'focus({{ workspace = "{workspace}" }})')
    time.sleep(0.4)


def key(*names):
    for name in names:
        *held, last = name.split("+")
        sh("wtype " + " ".join(["-M " + k for k in held] + ["-k " + last] + ["-m " + k for k in held]))
        time.sleep(0.05)


def write(text, enter=False):
    sh(f"wtype -d 12 '{text}'")
    if enter: key("Return")
    time.sleep(0.4)


def picture(name, x=0, y=0, w=W, h=H):
    """A part of the screen, with the pointer in it."""
    sh(f"grim -c -g '{x},{y} {w}x{h}' {OUT}/{name}.png")


# The Great Wave off Kanagawa, which is in the public domain. It comes with
# Omarchy and is one of the theme's six wallpapers. The others are photographs.
wave = "/usr/share/omarchy/themes/kanagawa/backgrounds/1-kanagawa.jpg"
sh(f"mkdir -p ~/.config/omarchy/themes/starship-dawn/backgrounds && cp {wave} $_/6-kanagawa.jpg")
# A few files to work on.
sh("""cp -r /home/kit/harbor ~/ && cd ~/harbor && git init -q -b main && git add .
git -c user.name=You -c user.email=you@example.com commit -qm 'Add the ferry times'""")
for name in ("ferry-ticket.pdf", "harbor-map.pdf", "tides.csv", "packing.md"): put("Downloads/" + name, "x" * 3000)
sh(f"magick {wave} -resize 900x ~/Downloads/island.jpg")
# Deck's starter Flight Kit, with the lines its installer adds for it.
sh("cp -r /home/out/parts/flight-kit ~/")
with (HOME / ".config/ghostty/config").open("a") as config: config.write("\nconfig-file = ~/flight-kit/ghostty/deck.conf\n")
zed = json.loads((HOME / "flight-kit/zed/settings.json").read_text())
zed["project_panel"]["default_width"] = 170
put(".config/zed/settings.json", json.dumps(zed | {
    "buffer_font_size": 13, "ui_font_size": 14, "restore_on_startup": "none", "auto_update": False, "disable_ai": True,
    "telemetry": {"diagnostics": False, "metrics": False}, "session": {"trust_all_worktrees": True},
    "enable_language_server": False, "title_bar": {"show_sign_in": False}}, indent=2))
# It fails for the browser, which can't change here.
sh("omarchy theme set starship-dawn || true")
sh("omazed setup")
put(".config/hatchway/config.json", '{"currencyRates": false}')
put(".config/dockside/config.json", '{"onboardingSeen": true, "autohide": "off"}')

dispatch('exec_cmd("omarchy-launch-shell")')
until(answers)
pointer = Pointer(W, H)
if scene.startswith("launcher"):
    pointer.move(W - 70, 250)
    time.sleep(1)
    picture(scene.replace("launcher", "theme"))
# A keyboard that stays, as a desktop has.
subprocess.Popen(["wtype", "-s", "600000", "-k", "Shift_L"])
# What ./enable.sh all does, and Dockside's "Turn it off" for Omarchy's own dock.
sh("""cd ~/.config/omarchy/plugins
starbay.hatchway/bin/hatchway install && starbay.hatchway/bin/hatchway setup hyprland --yes
omarchy plugin enable starbay.dockside && omarchy plugin disable omarchy.dock
starbay.comet/bin/comet install && omarchy restart shell""")
time.sleep(0.5)
until(answers)
pointer.move(min(1080, W - 70), 250)

script = scene.removesuffix("-phone") + ".py"
exec(compile((Path("/home/kit/scenes") / script).read_text(), script, "exec"))
