# A terminal and an editor in the theme's colors.
run("ghostty --working-directory=/home/you/harbor --font-size=11")
run("zed --foreground /home/you/harbor /home/you/harbor/ferries.py")
time.sleep(3)
pointer.click(300, 400)
for line in ("ls", "git log --oneline", "bat notes/walk.md", "python ferries.py"): write(line, enter=True)
pointer.move(500, 560)
picture("windows")
