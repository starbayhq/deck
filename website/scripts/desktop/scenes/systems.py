# Use Systems’ own window, with example readings in place of the monitoring process.
sh("""cd /home/out/parts/systems
python3 -IBS tools/package.py "$HOME/starbay.systems" &&
python3 -IBS tools/desktop.py "$HOME/starbay.systems" &&
cp /home/kit/systems-sample.py ~/.local/share/starbay/systems/*/monitor.py""")
sh("omarchy plugin disable starbay.dockside")
phone = scene.endswith("-phone")
# On the wide desktop the rocket lifts off to the right of the window.
left, top, width, height = (24, 116, W - 48, H - 140) if phone else (48, 96, 1040, 730)
pointer.move(W - 70, H * 2 // 3 if not phone else 62)
run("qs -n -p /home/you/.local/share/starbay/systems/*/shell.qml",
    float="true", size=f'"{width} {height}"', move=f'"{left} {top}"')
time.sleep(49)  # Collect a graph with the normal two-second sampling interval.
for i, page in enumerate(("overview", "tasks", "insights"), start=1):
    key(f"ctrl+{i}")
    time.sleep(1)
    picture(f"systems-{page}" + ("-phone" if phone else ""))
