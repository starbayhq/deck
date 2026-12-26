import { expect, test } from '@playwright/test';

test.describe('Starship wallpapers without JavaScript', () => {
  test.use({ javaScriptEnabled: false, reducedMotion: 'reduce' });

  test('the seven prints have 8K links and the four films wait for the reader', async ({ page }) => {
    const downloads: string[] = [];
    page.on('request', request => {
      if (request.url().endsWith('.webm')) downloads.push(request.url());
    });
    await page.goto('/#starship-dawn');
    const theme = page.locator('#starship-dawn');
    const toggle = theme.locator('summary');
    await toggle.focus();
    await page.keyboard.press('Enter');
    const prints = theme.locator('figcaption a');
    await expect(prints).toHaveCount(7);
    for (const link of await prints.all()) {
      await expect(link).toBeVisible();
      await expect(link).toHaveAttribute('href', /starship-(dawn|afterglow)\/blob\/main\/backgrounds\/0[1-4]-[\w-]+\.webp$/);
    }
    const videos = theme.locator('video');
    await expect(videos).toHaveCount(4);
    await expect(theme.locator('video[autoplay],video[loop]')).toHaveCount(0);
    for (const clip of await videos.all()) {
      await expect(clip).toHaveAttribute('controls', '');
      await expect(clip).toHaveAttribute('preload', 'none');
      await expect(clip).toHaveAttribute('poster', /^\/wallpapers\/.+\.webp$/);
    }
    await page.setViewportSize({ width: 320, height: 720 });
    await page.evaluate(() => { document.documentElement.style.fontSize = '200%'; });
    await expect.poll(() => page.evaluate(() => document.fonts.status)).toBe('loaded');
    for (const link of await prints.all()) {
      expect(await link.evaluate(el => el.scrollWidth <= el.clientWidth + 1)).toBe(true);
    }
    expect(downloads).toEqual([]);
  });
});

test('each preview decodes, plays and stops at five seconds', async ({ page }) => {
  await page.goto('/#starship-dawn');
  await page.locator('#starship-dawn summary').click();
  for (const video of await page.locator('#starship-dawn video').all()) {
    await video.evaluate(async (clip: HTMLVideoElement) => {
      await clip.play();
      clip.currentTime = clip.duration - 0.25;
    });
    await expect.poll(() => video.evaluate((clip: HTMLVideoElement) => clip.ended)).toBe(true);
    const info = await video.evaluate((clip: HTMLVideoElement) =>
      [clip.videoWidth, clip.videoHeight, Math.round(clip.duration * 30)]);
    expect(info).toEqual([1280, (await video.getAttribute('height')) === '720' ? 720 : 800, 150]);
  }
});
