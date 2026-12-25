#!/usr/bin/env python3
"""Draws the cursors that visitors can try, with Comet's own renderer.

    scripts/cursors.py [the comet folder]

It writes public/cursors/. Comet's arrow and hand are adapted from M3E Cursors
(MIT), whose notice is in public/cursors/LICENSE.txt and on /licenses.txt."""

from pathlib import Path
import json
import os
import sys
import tomllib

here = Path(__file__).resolve().parent.parent
deck = here.parent
parts = Path(os.environ.get("PARTS_DIR", deck.parent))
dawn = Path(os.environ.get("DAWN_DIR", parts / "starship-dawn"))
comet = Path(sys.argv[1]) if len(sys.argv) > 1 else parts / "comet"
sys.dont_write_bytecode = True
sys.path.insert(0, str(comet / "scripts"))
import artwork, palette, render  # noqa: E402

SIZE = 32
DAWN = tomllib.loads((dawn / "colors.toml").read_text())
LOOKS = dict(black=palette.look("black"), theme=palette.look("theme", DAWN))
for name, color in json.loads((here / "scripts/desktop/comet.json").read_text()).items():
    # A custom example must open the hex field, not select an existing swatch.
    assert (color in palette.swatches(DAWN)) == (name != "custom"), (name, color)
    LOOKS[name] = palette.look(color)
out = here / "public/cursors"
out.mkdir(exist_ok=True)
spots = {}
for cursor in artwork.CURSORS:
    if cursor.name not in ("default", "pointer", "text"): continue
    spots[cursor.name] = render.hot_spot(cursor, SIZE)
    for name, look in LOOKS.items():
        for size, suffix in ((SIZE, ""), (SIZE * 2, "-2x")):
            svg = next(iter(artwork.paint(cursor, look, "rounded", size)))
            (out / f"{name}-{cursor.name}{suffix}.png").write_bytes(render.png(render.draw(svg, size)))
        (out / f"{name}-{cursor.name}.svg").write_text(next(iter(artwork.paint(cursor, look, "rounded", 128))))
print(json.dumps(spots))
