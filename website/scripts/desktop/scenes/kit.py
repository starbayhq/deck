# One line in the Flight Kit, before and after.
run("ghostty --working-directory=/home/you", float="true", size='"640 240"', move='"320 240"')
time.sleep(1)
file = HOME / "flight-kit/ghostty/deck.conf"
for size in (12, 14):
    file.write_text(re.sub(r"font-size = \d+", f"font-size = {size}", file.read_text()))
    key("ctrl+shift+comma")
    time.sleep(0.5)
    write("clear", enter=True)
    write("grep font-size flight-kit/ghostty/deck.conf", enter=True)
    write("python harbor/ferries.py", enter=True)
    time.sleep(4)  # until Ghostty's message about the new settings is gone
    picture(f"kit-{size}", 300, 186, 680, 310)
