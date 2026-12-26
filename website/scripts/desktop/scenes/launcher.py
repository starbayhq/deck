# The whole desktop with Hatchway open, and what it does with a few words.
run("omawrite /home/you/harbor/notes/walk.md", 2)
run("omacalc", 2)
run("mpv --pause --force-window --keep-open /home/you/Downloads/first-light.webp", 3)
for words in ("Call Sam from the station", "The next ferry leaves at 09:40.", "#ffab73", "https://omarchy.org"):
    # It stays, to hand out what was copied.
    subprocess.Popen(["wl-copy", words], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(0.4)


def launcher(name, words="", view="", then=""):
    sh("hatchway run builtin:" + view if view else "omarchy-shell hatchway toggle")
    time.sleep(0.8)
    if words: write(words)
    if then: key(*then.split())
    time.sleep(0.4)
    if name == "desktop": picture(scene.replace("launcher", "desktop"))
    else: picture("launcher-" + name, W // 2 - 392, H // 4 - 17, 780, 508)
    # From a view, to an empty search, to closed.
    key("ctrl+a", "BackSpace", "Escape", "Escape")
    time.sleep(0.4)


launcher("desktop")
if scene.endswith("-phone"): sys.exit()
launcher("app", "zed")
launcher("time", "3pm london to nyc")
launcher("menu", "wifi")
launcher("clipboard", view="clipboard-history", then="Down")
launcher("files", "ferri", view="search-files")
launcher("windows", view="switch-windows")
launcher("emoji", "boat", view="emoji-picker")
