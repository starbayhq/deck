<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="public/brand/deck-dark.svg">
    <img src="public/brand/deck.svg" width="64" alt="">
  </picture><br>
  Starbay Deck’s website
</h1>

<p align="center">
  <a href="https://deck.starbayhq.com">Open the site</a> &nbsp; ✦ &nbsp;
  <a href="#run-locally">Run locally</a> &nbsp; ✦ &nbsp;
  <a href="#where-things-are">Where things are</a> &nbsp; ✦ &nbsp;
  <a href="../README.md#try-deck">Try Deck</a>
</p>

This folder builds the homepage of **Starbay Deck**, a personal Linux workstation built on Omarchy, for `deck.starbayhq.com`.
[Astro](https://astro.build) generates the static pages. The choices on the page work without JavaScript. The live site uses [Cloudflare Web Analytics](https://developers.cloudflare.com/web-analytics/) to count visits and measure page speed.

## Run locally

You need Node.js 22.23.4 or newer and pnpm 12.30.1. Start at the root of the Deck checkout.

```sh
cd website
pnpm install --frozen-lockfile
pnpm dev
```

Open the [homepage](http://localhost:4321/). Changes appear as you save. Run the other commands from `website/` too.

Before sending a change, run `pnpm check`, `pnpm build`, `pnpm test` and `pnpm shoot` in that order. Review the phone and desktop pictures in `shots/` in both themes.

| Command | What it does |
| --- | --- |
| `pnpm build` | Builds the site into `dist/` |
| `pnpm preview` | Serves the built site |
| `pnpm check` | Checks types |
| `pnpm check:brand` | Compares the local copies with `starbay-branding` and the two Systems marks with `systems/assets` |
| `pnpm test` | Tests the built site in a browser. Run `pnpm exec playwright install chromium` once before. With `--browser=all` it also uses Firefox and WebKit |
| `pnpm shoot` | Takes pictures of the built page in light and dark, on a desktop and on a phone |
| `node scripts/draw.mjs` | Draws the cabin in `src/assets/art/` again |
| `scripts/desktop/run.sh <new folder>` | Takes the pictures of the desktop again. It needs Omarchy and the checkouts below |
| `scripts/desktop/save.sh <folder>` | Puts those pictures in `public/screens/` |
| `scripts/cursors.py` | Draws the cursors in `public/cursors/` with Comet’s own code |

The build uses only the files in this folder. The brand check looks for `starbay-branding` and [Systems](https://github.com/starbayhq/systems) beside Deck. Set `BRANDING_DIR` to the branding checkout or `PARTS_DIR` to the folder containing Systems if they live elsewhere.

## Refresh the wallpaper previews

With the public [Dawn](https://github.com/starbayhq/starship-dawn) and
[Afterglow](https://github.com/starbayhq/starship-afterglow) checkouts beside
Deck, run [`scripts/wallpapers.sh`](scripts/wallpapers.sh). It uses ImageMagick
and FFmpeg with libvpx to make seven small WebP previews and four silent WebM
clips. It reads only the named Starship illustrations. The 8K originals stay
in the theme repositories. Playback starts only on request.

## Refresh the desktop pictures

Put `starship-dawn`, `hatchway`, `dockside`, `comet` and `systems` beside Deck or in `PARTS_DIR`. If the theme lives elsewhere, set `DAWN_DIR` to its checkout. The pictures use the last commit of each part and the [starter Flight Kit](../flight-kit/) from this Deck checkout.

Run `scripts/desktop/run.sh` with a new private folder. Inspect the pictures before running `scripts/desktop/save.sh` with the same folder. To refresh one set, append the arguments in the table to each command.

| Pictures | Arguments for `run.sh` | Argument for `save.sh` |
| --- | --- | --- |
| Desktop with and without the plugins | `launcher launcher-phone` | `desktop` |
| Dawn’s sunrise in Ghostty, then Ghostty and Zed | `windows windows-phone` | `windows` |
| Systems | `systems systems-phone` | `systems` |

Every scene uses Dawn’s [First Light](https://github.com/starbayhq/starship-dawn/blob/main/backgrounds/01-first-light.webp). The wide desktop matches the illustration’s 16∶9 proportions. The phone pictures come from narrower displays. Check that the rocket clears the launcher and that the top bar and dock stay in view. The Dawn scene runs the theme’s `./sample` in Ghostty, then selects the ferry time beside Zed.

The Systems window runs in the sandbox with [sample readings](scripts/desktop/systems-sample.py) in place of the live monitor. Its own health checks interpret those readings. Systems has a [separate installer](https://github.com/starbayhq/systems/blob/main/INSTALL.md).

To refresh just the Comet demo, run `scripts/cursors.py` and `scripts/desktop/run.sh <new folder> comet`. Inspect every picture before running `scripts/desktop/save.sh <folder> comet`. The demo, the cursors and the screenshots share the color samples in [comet.json](scripts/desktop/comet.json).

## Publish on Cloudflare

The [Wrangler configuration](wrangler.jsonc) names the Worker `deck-website` and serves `dist/` at `deck.starbayhq.com`. Keep that name and domain when connecting the Worker to Deck.

Automatic builds require the [Cloudflare Workers & Pages GitHub App](https://developers.cloudflare.com/workers/ci-cd/builds/git-integration/github-integration/#repository-access) to have access to `starbayhq/deck`. In the organization’s **Installed GitHub Apps**, choose **Configure** for that app. If **Repository access** is set to **Only select repositories**, include `deck` in the list.

In [Workers Builds](https://developers.cloudflare.com/workers/ci-cd/builds/advanced-setups/), choose `starbayhq/deck`, production branch `main` and root directory `website`. Use `pnpm build` for the build and `npx wrangler deploy` for deployment. Set the [include path](https://developers.cloudflare.com/workers/ci-cd/builds/build-watch-paths/) to `website/*` so changes elsewhere in Deck can skip the build.

After pushing a change under `website/` to `main`, open the build history for `deck-website`. Find the build triggered by your push, match its commit to the one you pushed and check that its version is serving traffic. Try [Comet](https://deck.starbayhq.com/#comet) on the live page.

## Where things are

```text
src/pages/index.astro   the homepage
src/data/site.ts        names, descriptions and links
src/components/         one file for each section of the page
src/assets/art/         the drawings of the cabin
public/screens/         pictures of the desktop
public/cursors/         Comet’s cursors, to try on the page
src/styles/             colors, type and layout
scripts/                checks and tools
scripts/desktop/        the desktop in the pictures
```

[AGENTS.md](AGENTS.md) has the rules, and says how to change the drawings and pictures.

## Design

The site uses the Starship Dawn and Starship Day palettes, Fraunces and Literata for reading, and Instrument Sans for controls. Keep `src/styles/colors.css`, the fonts and the artwork in `public/brand/` identical to the originals. The Systems marks come from the app’s [assets](https://github.com/starbayhq/systems/tree/main/assets). The rest come from Starbay’s branding files.

## License

The code and text are available under the [MIT License](../LICENSE). The Starbay names and logos are not part of it. The typefaces have their own license, the SIL Open Font License 1.1, in each folder of `src/assets/fonts/`. The cursors come from Comet, which adapts [M3E Cursors](https://github.com/XDanfr/M3E-Cursors). Both are under the MIT License, in [public/cursors/LICENSE.txt](public/cursors/LICENSE.txt).

The *First Light* wallpaper and terminal sunrise are part of [Starship Dawn](https://github.com/starbayhq/starship-dawn) by Arpit Jalan. [Dawn’s MIT license](public/screens/starship-dawn-LICENSE.txt) covers both.
