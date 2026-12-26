import { preview } from 'astro';
import { chromium } from '@playwright/test';
import { mkdirSync } from 'node:fs';

mkdirSync('shots', { recursive: true });
const server = await preview({ server: { host: '127.0.0.1', port: 4390 } });
const browser = await chromium.launch();

/** The whole page, its top, and each of its sections. */
async function shoot(/** @type {'light' | 'dark'} */ colorScheme, /** @type {number} */ width) {
  const phone = width < 600;
  const page = await browser.newPage({ viewport: { width, height: phone ? 844 : 900 }, colorScheme, isMobile: phone, hasTouch: phone });
  await page.goto(`http://127.0.0.1:${server.port}/`);
  await page.evaluate(async () => {
    await document.fonts.ready;
    await Promise.all(
      Array.from(document.images, (img) => {
        img.loading = 'eager';
        return img.decode();
      })
    );
  });
  const base = `shots/${width}-${colorScheme}`;
  await page.screenshot({ path: `${base}.png`, fullPage: true });
  await page.screenshot({ path: `${base}-hero.png` });
  if (width === 1440 || width === 390) {
    for (const section of await page.locator('main section[id]').all()) {
      await section.screenshot({ path: `${base}-${await section.getAttribute('id')}.png` });
    }
    const afterglow = page.locator('#starship-dawn details');
    await afterglow.locator('summary').click();
    await afterglow.screenshot({ path: `${base}-starship-afterglow.png` });
    // Include the unobstructed wallpaper and the other views of Systems and Dawn.
    for (const picker of await page.locator('#parts .pick, #systems .pick, #starship-dawn .pick').all()) {
      for (const choice of await picker.getByRole('radio').all()) {
        if (await choice.isChecked()) continue;
        await choice.check();
        await picker.screenshot({ path: `${base}-${await choice.inputValue()}.png` });
      }
    }
  }
  await page.close();
}

try {
  const widths = [320, 390, 768, 1024, 1440, 1920];
  await Promise.all(/** @type {const} */ (['dark', 'light']).flatMap((scheme) => widths.map((width) => shoot(scheme, width))));
} finally {
  await browser.close();
  await server.stop();
}
