# Run Dawn’s real sample, then show the same colors in a working project.
phone = scene.endswith("-phone")
sh("cp -r /home/out/parts/starship-dawn ~/starship-dawn")
go(2)
run("ghostty --working-directory=/home/you/starship-dawn", 2,
    float="true", size='"600 516"', move='"40 240"' if phone else '"72 138"')
time.sleep(1)
key(*["ctrl+equal"] * 5)
write("./sample", enter=True)
pointer.move(W // 3, H - 115)
picture(scene.replace("windows", "sunrise"))
go(1)
sh("sed -i 's/Bring the good lens/Bring the camera/' ~/harbor/notes/walk.md")
run("ghostty --working-directory=/home/you/harbor --font-size=11")
run("zeditor --foreground /home/you/harbor /home/you/harbor/ferries.py")
time.sleep(3)
pointer.click(300, 240)
if not phone:
    # The longest line is in the editor. Keep the entire time format visible.
    dispatch("window.resize({ x = -64, y = 0, relative = true })")
for line in ("ls", "git --no-pager diff", "python ferries.py"): write(line, enter=True)
# Highlight the ferry time in Dawn’s brighter selection colors.
y = 403 if phone else 550
pointer.drag((30, y), (326, y))
pointer.move(500, y)
picture(scene)
