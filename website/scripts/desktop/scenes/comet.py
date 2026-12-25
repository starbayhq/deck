# Comet's settings in the same colors as the cursors on the page.
samples = json.loads(Path("/home/kit/comet.json").read_text())
sh("comet settings")
for name, color in {"black": "black", "theme": "theme", **samples}.items():
    command = {"black": "black", "theme": "follow"}.get(name, f"fixed '{color}'")
    sh("comet " + command)
    until(lambda: json.loads(sh("omarchy-shell comet status")).get("color") == color)
    time.sleep(0.8)
    picture("comet-" + name, 360, 104, 560, 592)
