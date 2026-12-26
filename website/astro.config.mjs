// @ts-check
import { defineConfig, fontProviders } from 'astro/config';
import { appendFileSync, readdirSync } from 'node:fs';

/**
 * Starbay's typefaces, from our own server. Astro fingerprints them and makes
 * a fallback with the same metrics, so text doesn't jump when a font arrives.
 * @param {string} name @param {string} folder @param {string} weight @param {string[]} fallbacks
 */
const font = (name, folder, weight, fallbacks) => ({
  provider: fontProviders.local(),
  name,
  cssVariable: `--font-${folder}`,
  fallbacks,
  options: {
    variants: /** @type {[any]} */ ([
      { src: [`./src/assets/fonts/${folder}/variable.woff2`], weight, style: 'normal' }
    ])
  }
});

export default defineConfig({
  site: 'https://deck.starbayhq.com',
  trailingSlash: 'always',
  devToolbar: { enabled: false },
  // The homepage's two small stylesheets would each block the first paint.
  build: { inlineStylesheets: 'always' },
  integrations: [{
    name: 'cache-fingerprinted-assets',
    hooks: {
      'astro:build:done': ({ dir }) => {
        // List real files so a missing asset never gets an immutable 404.
        const rules = readdirSync(new URL('_astro/', dir), { recursive: true, encoding: 'utf8' })
          .filter(file => /\.(woff2|svg)$/.test(file))
          .map(file => `\n/_astro/${file.replaceAll('\\', '/')}\n  Cache-Control: public, max-age=31536000, immutable\n`);
        appendFileSync(new URL('_headers', dir), rules.join(''));
      }
    }
  }],
  fonts: [
    font('Fraunces', 'fraunces', '100 900', ['Georgia', 'serif']),
    font('Literata', 'literata', '200 900', ['Georgia', 'serif']),
    font('JetBrains Mono', 'jetbrains-mono', '100 800', ['ui-monospace', 'monospace']),
    font('Instrument Sans', 'instrument-sans', '400 700', ['system-ui', 'sans-serif'])
  ]
});
