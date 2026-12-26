import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { strictEqual } from 'node:assert';

const source = process.env.BRANDING_DIR ?? '../../starbay-branding';
let count = 0;
function check(copy, original, root = source) {
  strictEqual(readFileSync(copy).equals(readFileSync(join(root, original))), true, copy);
  count++;
}
for (const name of ['favicon.svg', 'favicon.ico', 'social-preview.png']) check('public/' + name, 'deck/' + name);
for (const name of [
  'logo-with-name.svg',
  'logo-with-name-dark.svg',
  'icon-192.png',
  'icon-512.png',
  'icon-maskable-512.png'
]) {
  check('public/brand/' + name, 'deck/' + name);
}
for (const name of ['starbay', 'pilot', 'outpost', 'logbook']) check(`public/brand/${name}-dark.svg`, `${name}/logo-dark.svg`);
for (const name of ['deck', 'hatchway', 'dockside', 'comet']) {
  for (const suffix of ['', '-dark']) check(`public/brand/${name}${suffix}.svg`, `${name}/logo${suffix}.svg`);
}
for (const suffix of ['', '-dark']) {
  check(`public/brand/systems${suffix}.svg`, `systems/assets/logo${suffix}.svg`, process.env.PARTS_DIR ?? '../..');
}
check('public/apple-touch-icon.png', 'deck/icon-180.png');
check('src/styles/colors.css', 'tokens/colors.css');
for (const font of ['fraunces', 'literata', 'instrument-sans', 'jetbrains-mono']) {
  for (const file of ['variable.woff2', 'LICENSE'])
    check(`src/assets/fonts/${font}/${file}`, `type/${font}/${file}`);
}
console.log(`${count} files match Starbay’s originals.`);
