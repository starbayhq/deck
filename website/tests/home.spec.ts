import { expect, test, type Page } from '@playwright/test';
import { docs, parts, site, starbay } from '../src/data/site';
import { existsSync, readFileSync } from 'node:fs';

const widths = [320, 360, 390, 430, 600, 640, 768, 820, 959, 960, 1024, 1280, 1440, 1920];

let errors: string[] = [];
test.beforeEach(async ({ page, baseURL }) => {
  errors = [];
  page.on('pageerror', (error) => errors.push(error.message));
  page.on('response', (response) => {
    if (!response.ok() && response.request().resourceType() !== 'document') errors.push(response.url());
  });
  await page.route('**/*', (route) => {
    const url = new URL(route.request().url());
    if (url.origin === baseURL) return route.continue();
    errors.push(url.href);
    return route.abort();
  });
});
test.afterEach(() => {
  expect(errors).toEqual([]);
});

async function checkLayout(page: Page) {
  // Firefox disables promise callbacks inside pages with scripting switched off.
  await page.evaluate(() => {
    for (const image of document.images) image.loading = 'eager';
  });
  await expect
    .poll(() =>
      page.evaluate(
        () =>
          document.fonts.status === 'loaded' &&
          Array.from(document.images).every((img) => img.complete && img.naturalWidth > 0)
      )
    )
    .toBe(true);
  const issues = await page.evaluate(() => {
    const blocks = document.querySelectorAll(
      'body, main, header, footer, .wrap, section[id], h1, h2, h3, p, figure, dl, fieldset, label, pre, .swap, .field'
    );
    return Array.from(blocks)
      .filter((el) => el.scrollWidth > el.clientWidth + 1)
      .map((el) => el.tagName + '#' + el.id);
  });
  expect(issues).toEqual([]);
}

async function contrast(page: Page) {
  return page.evaluate(() => {
    const ctx = document.createElement('canvas').getContext('2d', { willReadFrequently: true })!;
    const luminance = (color: string) => {
      ctx.fillStyle = color;
      ctx.fillRect(0, 0, 1, 1);
      const [r, g, b] = Array.from(ctx.getImageData(0, 0, 1, 1).data, (x) => {
        const c = x / 255;
        return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
      });
      return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    };
    const results = [];
    for (const element of document.querySelectorAll<HTMLElement>('body *:not(svg, svg *)')) {
      if (
        !element.getClientRects().length ||
        !Array.from(element.childNodes).some((n) => n.nodeType === 3 && n.textContent?.trim())
      )
        continue;
      let background = element;
      while (getComputedStyle(background).backgroundColor === 'rgba(0, 0, 0, 0)' && background.parentElement)
        background = background.parentElement;
      const ink = luminance(getComputedStyle(element).color);
      const paper = luminance(getComputedStyle(background).backgroundColor);
      const ratio = (Math.max(ink, paper) + 0.05) / (Math.min(ink, paper) + 0.05);
      results.push({ text: element.innerText.slice(0, 28), ratio });
    }
    return results.sort((a, b) => a.ratio - b.ratio);
  });
}

for (const colorScheme of ['light', 'dark'] as const) {
  test.describe(colorScheme, () => {
    test.use({ colorScheme, reducedMotion: 'reduce' });

    test('fits phones through large displays, with local fonts and no motion', async ({ page }) => {
      await page.goto('/');
      for (const width of widths) {
        await test.step(String(width), async () => {
          await page.setViewportSize({ width, height: width < 500 ? 740 : 900 });
          await checkLayout(page);
          const logo = await page.locator('.home img:visible').boundingBox();
          expect(logo!.width / logo!.height).toBeCloseTo(380 / 96, 2);
          expect(logo!.height).toBeGreaterThanOrEqual(32);
          expect(await page.evaluate(() => document.getAnimations().length)).toBe(0);
        });
      }
      expect(
        await page.evaluate(() =>
          Array.from(document.fonts)
            .filter((f) => f.status === 'loaded')
            .map((f) => f.family)
        )
      ).toEqual(
        expect.arrayContaining(
          ['Fraunces', 'Literata', 'Instrument Sans', 'JetBrains Mono'].map((name) =>
            expect.stringContaining(name)
          )
        )
      );
      await page.setViewportSize({ width: 768, height: 850 });
      await page.addStyleTag({ content: 'html {font-size: 200%}' });
      await checkLayout(page);
      await page.setViewportSize({ width: 320, height: 740 });
      await checkLayout(page);
      await expect(page.getByRole('radio', { name: '14' })).toBeVisible();
    });

    test('text contrast passes, whatever is chosen', async ({ page }) => {
      await page.goto('/');
      await page.locator('#comet summary').click();
      for (const choice of ['first', 'last'] as const) {
        for (const group of await page.locator('fieldset').all()) await group.getByRole('radio')[choice]().check();
        const results = await contrast(page);
        expect(results.length).toBeGreaterThan(80);
        expect(results.filter((row) => row.ratio < 4.5)).toEqual([]);
      }
    });

    test('the header, product list and sections follow the same priority', async ({ page }) => {
      await page.goto('/');
      const priority = ['hatchway', 'systems', 'flight-kit', 'dockside', 'starship-dawn', 'comet'];
      const links = (selector: string) => page.locator(selector).evaluateAll((items) =>
        items.map((item) => (item as HTMLAnchorElement).hash.slice(1))
      );
      expect(await links('header nav a')).toEqual(['parts', ...priority.slice(0, 3), 'tools', 'install']);
      expect(await links('#parts ol a')).toEqual(priority);
      const sections = await page.locator('main section[id]').evaluateAll(items => items.map(item => item.id));
      expect(sections).toEqual(['parts', ...priority, 'tools', 'install']);
    });

    test('every part has a place in the list and a section that says what it is', async ({ page }) => {
      await page.goto('/');
      const list = page.locator('#parts').getByRole('listitem');
      await expect(list).toHaveCount(parts.length);
      for (const [i, part] of parts.entries()) {
        await expect(list.nth(i)).toContainText(part.kind);
        await expect(list.nth(i)).toContainText(part.when);
        await list.nth(i).getByRole('link', { name: part.name }).click();
        await expect(page).toHaveURL(new RegExp(`#${part.id}$`));
        const section = page.locator(`#${part.id}`);
        await expect(section).toBeInViewport();
        await expect(section.getByRole('heading', { level: 2 })).toContainText(part.name);
        await expect(section).toContainText(part.kind);
        await expect(section.getByRole('link', { name: `${part.name} on GitHub` })).toHaveAttribute('href', part.repo);
        // All four plugins have a mark and a tagline.
        const mark = section.locator('.mark:visible');
        if (!('tagline' in part)) await expect(mark).toHaveCount(0);
        else {
          await expect(section).toContainText(part.tagline);
          await expect(mark).toHaveAttribute('src', `/brand/${part.id}${colorScheme === 'dark' ? '-dark' : ''}.svg`);
        }
      }
    });

    test('404 is usable with a small screen and no motion', async ({ page }) => {
      await page.setViewportSize({ width: 320, height: 740 });
      const response = await page.goto('/missing/');
      expect(response?.status()).toBe(404);
      await checkLayout(page);
      expect((await contrast(page)).filter((row) => row.ratio < 4.5)).toEqual([]);
      await expect(page.locator('.home img:visible')).toHaveAttribute(
        'src',
        '/brand/logo-with-name' + (colorScheme === 'dark' ? '-dark' : '') + '.svg'
      );
      await expect(page.getByRole('link', { name: 'Back to Starbay Deck' })).toBeInViewport();
    });

    for (const javaScriptEnabled of [true, false]) {
      test.describe(javaScriptEnabled ? 'scripts enabled' : 'without scripts', () => {
        test.use({ javaScriptEnabled, hasTouch: true, viewport: { width: 320, height: 740 } });

        test('a tap changes the picture, and another brings it back', async ({ page }) => {
          await page.goto('/');
          await expect(page.locator('.home img:visible')).toHaveAttribute(
            'src',
            '/brand/logo-with-name' + (colorScheme === 'dark' ? '-dark' : '') + '.svg'
          );
          await expect(page.getByRole('button', { name: /Switch/ })).toHaveCount(javaScriptEnabled ? 1 : 0);
          await page.getByRole('link', { name: 'See what’s in it' }).tap();
          await expect(page).toHaveURL(/#parts$/);
          // Each choice shows its own picture, and hides the others from everyone.
          for (const id of ['parts', 'hatchway', 'systems', 'flight-kit', 'starship-dawn', 'comet']) {
            const section = page.locator(`#${id}`);
            const radios = await section.getByRole('radio').all();
            for (const radio of [...radios.slice(1), radios[0]]) {
              const box = (await radio.boundingBox())!;
              expect(Math.min(box.height, box.width)).toBeGreaterThanOrEqual(44);
              await radio.tap();
              await expect(radio).toBeChecked();
              const value = await radio.getAttribute('value');
              const picture = section.locator('.swap .picture').getByRole('img');
              await expect(picture).toHaveCount(1);
              const prefix = { hatchway: 'launcher-', comet: 'comet-', 'flight-kit': 'kit-' }[id] ?? '';
              await expect(picture).toHaveAttribute('src', `/screens/${prefix}${value}.webp`);
            }
          }
          await checkLayout(page);
        });

        test('Tab, Enter and arrow keys work with visible focus', async ({ page }) => {
          await page.goto('/');
          await page.keyboard.press('Tab');
          await expect(page.locator('.skip-link')).toBeFocused();
          await page.keyboard.press('Enter');
          await expect(page).toHaveURL(/#main$/);
          async function tabToChoice() {
            for (let i = 0; i < 20; i++) {
              await page.keyboard.press('Tab');
              await expect(page.locator(':focus')).toHaveCSS('outline-style', 'solid');
              if (await page.locator('input:focus').count()) break;
            }
          }
          await tabToChoice();
          await expect(page.getByRole('radio', { name: 'With plugins' })).toBeFocused();
          await page.keyboard.press('ArrowRight');
          await expect(page.getByRole('radio', { name: 'Theme only' })).toBeChecked();
          await expect(page.locator('#parts .picture:visible')).toHaveAttribute('href', '/screens/theme.webp');
          await tabToChoice();
          const pictures = page.locator('#hatchway .picture').getByRole('img');
          await expect(page.getByRole('radio', { name: 'Open an app' })).toBeFocused();
          await page.keyboard.press('ArrowDown');
          await expect(page.getByRole('radio', { name: 'Get a quick answer' })).toBeChecked();
          await expect(pictures).toHaveAttribute('alt', /10:00 in New York/);
          await page.keyboard.press('ArrowUp');
          await expect(page.getByRole('radio', { name: 'Open an app' })).toBeChecked();
        });

        test('Systems follows one example from the overview to a memory limit', async ({ page }) => {
          await page.goto('/#systems');
          const section = page.locator('#systems');
          await section.getByRole('radio', { name: 'Overview' }).focus();
          for (const [title, caption] of [['Tasks', 'five processes'], ['Insights', 'own memory limit']]) {
            await page.keyboard.press('ArrowRight');
            await expect(section.getByRole('radio', { name: title })).toBeFocused();
            await expect(section.locator('figcaption:visible')).toContainText(caption);
            await expect(section.locator('.picture:visible')).toHaveAttribute('href', `/screens/systems-${title.toLowerCase()}.webp`);
          }
          await expect(section.getByRole('link', { name: 'Turn on Systems' })).toHaveAttribute(
            'href', 'https://github.com/starbayhq/deck/blob/main/docs/installation.md#systems-desktop'
          );
        });

        test('Dawn switches from the sunrise to selected text in Ghostty', async ({ page }) => {
          await page.goto('/#starship-dawn');
          const dawn = page.locator('#starship-dawn');
          const picture = dawn.locator('.picture:visible');
          await expect(picture).toHaveAttribute('href', '/screens/sunrise.webp');
          await dawn.getByRole('radio', { name: 'Sunrise' }).focus();
          await page.keyboard.press('ArrowRight');
          await expect(dawn.getByRole('radio', { name: 'Ghostty and Zed' })).toBeChecked();
          await expect(picture).toHaveAttribute('href', '/screens/windows.webp');
          await expect(dawn.locator('.swap figcaption:visible')).toContainText('bright ivory on green');
        });

        test('Comet’s palette and custom example work from the keyboard', async ({ page }) => {
          await page.goto('/#comet');
          const comet = page.locator('#comet');
          const picture = comet.locator('.picture').getByRole('img');
          await comet.getByRole('radio', { name: 'Black and gray' }).focus();
          for (const name of ['Match theme', 'Red #fb948e', 'Green #a7c489', 'Blue #8fb4df', 'Magenta #d6a1c7', 'Custom #006b68']) {
            await page.keyboard.press('ArrowRight');
            const choice = comet.getByRole('radio', { name, exact: true });
            await expect(choice).toBeChecked();
            await expect(choice).toBeFocused();
            await expect(choice).toHaveCSS('outline-style', 'solid');
            await expect(picture).toHaveAttribute('src', `/screens/comet-${await choice.inputValue()}.webp`);
          }
          await expect(picture).toHaveAttribute('alt', /#006b68/);
          await page.keyboard.press('Tab');
          await expect(comet.locator('summary')).toBeFocused();
          await page.keyboard.press('Enter');
          const commands = comet.getByLabel('Commands to update Comet');
          await expect(commands).toBeVisible();
          await expect(commands.locator('span')).toHaveText(['omarchy plugin update starbay.comet', 'omarchy restart shell', 'comet settings']);
          await checkLayout(page);
        });
      });
    }
  });
}

test.describe('early input', () => {
  test.use({ hasTouch: true, viewport: { width: 390, height: 844 } });
  test('first taps while fonts are pending survive load and the theme persists', async ({ page }) => {
    await page.emulateMedia({ colorScheme: 'light' });
    let release!: () => void;
    const gate = new Promise<void>((resolve) => {
      release = resolve;
    });
    await page.route('**/*.woff2', async (route) => {
      await gate;
      await route.continue();
    });
    await page.goto('/', { waitUntil: 'domcontentloaded' });
    try {
      await page.getByRole('button', { name: 'Switch to the dark theme' }).tap();
      await page.getByRole('radio', { name: '14' }).tap();
      expect(await page.evaluate(() => document.readyState)).not.toBe('complete');
    } finally {
      release();
    }
    await page.waitForLoadState('load');
    await expect(page.getByRole('radio', { name: '14' })).toBeChecked();
    await page.reload();
    await expect(page.locator('html')).toHaveCSS('color-scheme', 'dark');
    await page.getByRole('button', { name: 'Switch to the light theme' }).tap();
    await page.emulateMedia({ colorScheme: 'dark' });
    await expect(page.locator('.home img:visible')).toHaveAttribute('src', '/brand/logo-with-name-dark.svg');
  });
});

test('homepage links, metadata and install commands', async ({ page }) => {
  await page.goto('/');
  await expect(page).toHaveTitle(site.title);
  await expect(page.locator('h1')).toHaveText('Your workstation. At your command.');
  await expect(page.locator('link[rel="canonical"]')).toHaveAttribute('href', 'https://deck.starbayhq.com/');
  for (const [name, value] of Object.entries({
    title: site.title,
    description: site.description,
    image: 'https://deck.starbayhq.com/social-preview.png',
    'image:alt': site.previewAlt
  })) {
    await expect(page.locator(`meta[property="og:${name}"]`)).toHaveAttribute('content', value);
  }
  const links = await page.locator('a').evaluateAll((anchors) => anchors.map((a) => a.getAttribute('href')!));
  expect(new Set(links.filter((link) => link.startsWith('https:')))).toEqual(
    new Set([
      starbay.url,
      ...starbay.projects.map(({ url }) => url).filter((url) => url !== 'https://deck.starbayhq.com'),
      ...parts.map(({ repo }) => repo),
      'https://github.com/starbayhq/deck/blob/main/docs/installation.md#systems-desktop',
      ...['01-first-light', '02-cloudbreak', '03-first-orbit'].map(
        file => `https://github.com/starbayhq/starship-dawn/blob/main/backgrounds/${file}.webp`),
      ...['01-flight-14-at-dawn', '02-raptor', '03-green-hour', '04-afterimage'].map(
        file => `https://github.com/starbayhq/starship-afterglow/blob/main/backgrounds/${file}.webp`),
      `${docs}/appearance.md#show-the-sunrise-in-bash`,
      site.maker.website,
      site.omarchy,
      site.repo,
      site.repo + '#try-deck',
      ...['doctor.md', 'doctor.md#compare-checks', 'doctor.md#limit-a-foreground-job', 'handbook.md',
        'isolated-gui.md', 'jobs.md', 'personalization.md#choose-who-owns-each-file', 'readiness.md#before-a-restart', 'recovery-archive.md#check-coverage',
        'rehearse-vm.md#full-flight-kit', 'release.md#guest-results', 'update-impact.md'].map(path => `${docs}/${path}`),
      site.repo + '/blob/main/LICENSE'
    ])
  );
  for (const href of links) {
    if (href.startsWith('#')) await expect(page.locator(href)).toHaveCount(1);
    if (href.startsWith('/')) expect(existsSync('dist' + href)).toBeTruthy();
  }
  // The homepage and the checkout should give a newcomer the same instructions.
  const readme = readFileSync('../README.md', 'utf8');
  const install = readme.split('## Try Deck\n')[1].split('```sh\n')[1].split('```')[0];
  expect(await page.getByLabel('Commands to install Deck').textContent()).toBe(install);
  await expect(page.getByLabel('Command to turn on the plugins')).toHaveText('./enable.sh all');
  // The same commands as “Take the starter Flight Kit for a spin”.
  const kit = readme.split('## Take the starter Flight Kit for a spin\n')[1].split('\n## ')[0];
  const commands = Array.from(kit.matchAll(/```sh\n([\s\S]*?)```/g), match => match[1]).join('');
  expect(await page.getByLabel('Commands to add a Flight Kit').textContent()).toBe(commands);
  const dotfiles = readme.split('## Keep your dotfiles\n')[1].split('\n## ')[0];
  const previews = Array.from(dotfiles.matchAll(/```sh\n([\s\S]*?)```/g), match => match[1]);
  expect(await page.getByLabel(/^Command to preview just/).allTextContents()).toEqual(previews);
  expect(readFileSync('dist/index.html', 'utf8')).not.toMatch(/—|href="\/handbook/);
  await expect(page.locator('#install')).toContainText('v0.1 is in testing');
  await expect(page.locator('#install')).toContainText('Systems widget');
  await expect(page.locator('#tools dt')).toHaveText(['./doctor.sh', './doctor.sh --crashes', './doctor.sh --share']);
  await expect(page.locator('#tools')).toContainText('without installing Deck');
});

test('the footer says who makes Deck, and shows where you are', async ({ page }) => {
  await page.goto('/');
  const { maker } = site;
  const footer = page.locator('footer');
  await expect(footer.getByRole('link', { name: maker.name })).toHaveAttribute('href', maker.website);
  await expect(footer.locator('.fleet a').first()).toHaveAttribute('href', starbay.url);
  await expect(footer.locator('.fleet strong')).toHaveText(['Starbay', 'Pilot', 'Outpost', 'Logbook', 'Deck']);
  await expect(footer.locator('.fleet a').filter({ hasText: 'You are here' })).toHaveText(/Deck/);
  await expect(page.locator('meta[name="author"]')).toHaveAttribute('content', maker.name);
  const facts = JSON.parse((await page.locator('script[type="application/ld+json"]').textContent())!);
  expect(facts.author).toMatchObject({ name: maker.name, url: maker.website });
});

test('404 returns a real error, stays out of search and links home', async ({ page }) => {
  expect((await page.goto('/missing/page/'))?.status()).toBe(404);
  await expect(page.locator('meta[name="robots"]')).toHaveAttribute('content', 'noindex');
  await expect(page.locator('h1')).toHaveText('Page not found');
  await expect(page.locator('link[as="image"]')).toHaveCount(0);
  await page.getByRole('link', { name: 'Back to Starbay Deck' }).click();
  await expect(page).toHaveURL('/');
});

test('scrolling through the page only downloads the selected screenshots', async ({ page }) => {
  const downloaded = new Set<string>();
  page.on('request', request => {
    if (new URL(request.url()).pathname.startsWith('/screens/')) downloaded.add(request.url());
  });
  await page.goto('/');
  const selected = page.locator('.picture:visible img');
  for (const image of await selected.all()) {
    await image.scrollIntoViewIfNeeded();
    await expect.poll(() => image.evaluate((img: HTMLImageElement) => img.naturalWidth)).toBeGreaterThan(0);
  }
  const shown = await selected.evaluateAll((images: HTMLImageElement[]) => images.map(img => img.currentSrc));
  expect(downloaded).toEqual(new Set(shown));
});

test('First Light keeps its full height and phones get their own layout', async ({ page }) => {
  await page.goto('/');
  await expect(page.locator('#parts cite')).toHaveText('First Light');
  for (const width of [390, 1440]) {
    await page.setViewportSize({ width, height: 900 });
    for (const choice of await page.locator('input:is([name="desktop"], [name="dawn"], [name="systems"])').all()) {
      const name = await choice.inputValue();
      await choice.check();
      const image = page.locator(`a[href="/screens/${name}.webp"] img`);
      await image.scrollIntoViewIfNeeded();
      // Switching the visible view can start a lazy load after the click.
      await expect.poll(() => image.evaluate((img: HTMLImageElement) =>
        img.complete && img.naturalWidth > 0 ? img.currentSrc : ''
      )).toMatch(new RegExp(`/screens/${name}${width < 640 ? '-phone' : '(-small)?'}\\.webp$`));
      const shown = await image.evaluate((img: HTMLImageElement) => {
        const rect = img.getBoundingClientRect();
        return { ratio: img.naturalWidth / img.naturalHeight, rendered: rect.width / rect.height };
      });
      expect(shown.rendered).toBeCloseTo(shown.ratio, 2);
      // Omarchy fills the display. Anything wider than First Light would trim the sky.
      expect(shown.ratio).toBeLessThanOrEqual(3840 / 2160 + 0.001);
      if (name === 'desktop' || name === 'theme') {
        expect(shown.ratio).toBeCloseTo(width === 390 ? 1040 / 900 : 16 / 9, 2);
      }
    }
  }
});

test('the mouse becomes Comet, in the color that is chosen', async ({ page, request }) => {
  await page.goto('/');
  const field = page.locator('#comet .field');
  for (const choice of await page.locator('#comet').getByRole('radio').all()) {
    await choice.check();
    const color = await choice.inputValue();
    for (const [where, cursor, spot] of [[field, 'default', '3 2'], [field.locator('p').first(), 'text', '16 16'], [choice, 'pointer', '11 2']] as const) {
      const sample = field.locator(`img.${cursor}:visible`);
      await expect(sample).toHaveAttribute('src', `/cursors/${color}-${cursor}.svg`);
      const css = await sample.evaluate((el) => getComputedStyle(el).cursor);
      await expect(where).toHaveCSS('cursor', css);
      expect(css).toContain(`/cursors/${color}-${cursor}.png`);
      expect(css).toMatch(new RegExp(`${spot}, ${cursor}$`));
      for (const file of css.match(/\/cursors\/[\w-]+\.png/g)!) expect((await request.get(file)).ok()).toBeTruthy();
    }
  }
});

test('manifest, icons, sitemap and social image are present', async ({ request }) => {
  const manifest = await (await request.get('/site.webmanifest')).json();
  expect(manifest.name).toBe(site.name);
  const icons = manifest.icons.map((icon: { src: string }) => icon.src);
  for (const url of [...icons, '/favicon.ico', '/favicon.svg', '/apple-touch-icon.png', '/licenses.txt']) {
    expect((await request.get(url)).ok()).toBeTruthy();
  }
  const preview = await (await request.get('/social-preview.png')).body();
  expect([preview.readUInt32BE(16), preview.readUInt32BE(20)]).toEqual([1280, 640]);
  const licenses = await (await request.get('/licenses.txt')).text();
  expect(licenses).toContain('SIL OPEN FONT LICENSE');
  expect(licenses).toContain('M3E Cursor contributors');
  expect(licenses).toContain('Starship Dawn · First Light');
  expect(licenses).toContain(readFileSync('public/screens/starship-dawn-LICENSE.txt', 'utf8'));
  expect(licenses).toContain(readFileSync('public/wallpapers/afterglow-LICENSE.txt', 'utf8'));
  expect(await (await request.get('/robots.txt')).text()).toContain('https://deck.starbayhq.com/sitemap.xml');
  expect(await (await request.get('/sitemap.xml')).text()).toContain('<loc>https://deck.starbayhq.com/</loc>');
});

test('the build gives only fingerprinted fonts and drawings long-lived cache entries', () => {
  const headers = readFileSync('dist/_headers', 'utf8');
  const cached = Array.from(headers.matchAll(/^(\/\S+)\n  Cache-Control: public, max-age=31536000, immutable$/gm), match => match[1]);
  const html = readFileSync('dist/index.html', 'utf8');
  const assets = html.match(/\/_astro\/(?:fonts\/[a-f0-9]+\.woff2|cabin-[\w-]+\.[\w-]+\.svg)/g);
  expect(cached.sort()).toEqual([...new Set(assets)].sort());
  for (const path of cached) expect(existsSync(`dist${path}`)).toBe(true);
});

test('motion is idle and a blocked storage preference does not break switching', async ({ page }) => {
  await page.addInitScript(() =>
    Object.defineProperty(window, 'localStorage', {
      get() {
        throw new Error('blocked');
      }
    })
  );
  await page.emulateMedia({ colorScheme: 'light', reducedMotion: 'no-preference' });
  await page.goto('/');
  expect(await page.evaluate(() => document.getAnimations().length)).toBe(0);
  await page.getByRole('button', { name: /Switch to the dark/ }).click();
  await expect(page.locator('html')).toHaveCSS('color-scheme', 'dark');
});

for (const [colorScheme, name, saved] of [['light', 'day'], ['dark', 'dawn'], ['dark', 'day', 'light']] as const) {
  test(`${saved ? 'saved ' : ''}${name} drawing fits its screen, loads early and alone and keeps clear of the words`, async ({ browser, baseURL }) => {
    const sizes = saved ? [390, 1440] : [320, 390, 768, 831, 832, 960, 1024, 1280, 1440, 1920, 2560];
    for (const width of sizes) {
      const context = await browser.newContext({ baseURL, colorScheme, viewport: { width, height: width < 500 ? 740 : 900 } });
      const page = await context.newPage();
      if (saved) await page.addInitScript(theme => localStorage.setItem('starbay.theme', theme), saved);
      const drawings: string[] = [];
      page.on('request', (request) => {
        if (request.url().includes('/cabin-')) drawings.push(request.url().replace(/.*\/cabin-([a-z-]+)\..*/, '$1'));
      });
      await page.goto('/');
      const art = page.locator('.hero img:visible');
      await expect(art).toHaveCount(1);
      await expect(art).toHaveAttribute('alt', /cabin on a grassy hillside/);
      await expect.poll(() => art.evaluate((img: HTMLImageElement) => img.complete && img.naturalWidth > 0)).toBe(true);
      expect(drawings).toEqual([width < 832 ? `${name}-phone` : name]);
      // The link in the head asked for it. The image itself would ask later.
      const askedBy = await page.evaluate(() =>
        performance
          .getEntriesByType('resource')
          .filter((entry) => entry.name.includes('/cabin-'))
          .map((entry) => (entry as PerformanceResourceTiming).initiatorType)
      );
      expect(askedBy, `asked by at ${width}`).toEqual(['link']);

      const box = (await art.boundingBox())!;
      const hero = (await page.locator('.hero').boundingBox())!;
      expect(box.width).toBeCloseTo(width, 0);
      expect(box.y + box.height).toBeCloseTo(hero.y + hero.height, 0);
      const actions = (await page.locator('.actions').boundingBox())!;
      const bottom = (actions.y + actions.height - box.y) / box.height;
      // The hills start 58% down the wide drawing. On the phone one, the mountain starts 8% down.
      expect(bottom, `words at ${width}`).toBeLessThan(width < 832 ? 0.1 : 0.59);
      // The roof can lose sky above it, never its ridge or chimney.
      expect(-box.y / box.height, `crop at ${width}`).toBeLessThan(0.1);
      if (width >= 832) {
        // Larger text wraps before it reaches the ship.
        await page.addStyleTag({ content: 'html { font-size: 200% }' });
        const links = await page.locator('.actions a').evaluateAll((all) => all.map((a) => a.getBoundingClientRect().right));
        expect(Math.max(...links) / width, `large text at ${width}`).toBeLessThan(0.5);
      }
      await context.close();
    }
  });
}
