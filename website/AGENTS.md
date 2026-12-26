# Working on the Starbay Deck website

- Keep one homepage. Deck v0.1 is in testing. Check claims against Deck’s scripts and starter files in the parent folder. Keep the install commands the same as [Deck’s README](../README.md#try-deck).
- Say what each part of Deck is before you show it, in words for somebody who has never used Omarchy. Give all five of them a section of their own: Starship Dawn, Hatchway, Dockside, Comet and the Flight Kit. Their names, summaries and links are in `src/data/site.ts`.
- Say what is on from the start and what isn’t. Install selects Starship Dawn, leaves all four plugins and the Systems desktop app off, makes Afterglow and the Bash sunrise available, and adds a Flight Kit only when somebody asks for one.
- Every choice on the page must work by keyboard and touch with JavaScript disabled.
- Follow the Starbay brand guides. Copy approved logos, icons, colors and fonts unchanged. Keep font licenses with the fonts and leave the logo license open.
- Write short sentences with curly quotes, sentence case and no em dashes. Keep old product names, personal details and private paths out. Use Dawn’s MIT-licensed *First Light* illustration in the screenshots. Keep its license in `public/screens/starship-dawn-LICENSE.txt` and the stock Omarchy photographs out of the pictures.
- Redraw the cabin with `scripts/draw.mjs`, never by hand. Keep its sky flat behind the headline, keep the cabin on dry land, and keep the text on its screen abstract. Leave out the cat, a telescope and any words or logos.
- Use local assets only. No tracking code or automatic motion. The live site uses Cloudflare Web Analytics, so don’t claim that it has no analytics. Inspect screenshots before publishing them.
- Run the checks in [README.md](README.md) from `website/`. Review the mobile and desktop captures in both themes.
- Ask the owner before you commit, push or publish.

## Drawings, logos and screenshots

The cabin drawings are in [src/assets/art/](src/assets/art/), one per theme for wide screens and one for phones. Edit [scripts/draw.mjs](scripts/draw.mjs) and run `node scripts/draw.mjs` to redraw all four. Don’t edit the SVGs by hand.

Run `pnpm check:brand` with `starbay-branding` beside the Deck checkout or set `BRANDING_DIR` to its location.

The pictures in `public/screens/` show the real desktop. `scripts/desktop/run.sh` starts Omarchy’s own shell in a sandbox, with the theme, launcher, dock and cursor turned on, and opens real apps with made-up files from `scripts/desktop/harbor/`. It uses the last commit of each part, has no network and never touches the desktop you are using. Run it into a new folder, look at every picture for private details, and then run `scripts/desktop/save.sh` with that folder. Never draw a window by hand.

Visitors can try Comet in a box on the page. `scripts/cursors.py` draws those cursors with Comet’s own code and prints the points they click with, which are in `src/components/Comet.astro`. Keep `public/cursors/LICENSE.txt` with them.
