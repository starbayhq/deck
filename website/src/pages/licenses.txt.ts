import { readFileSync } from 'node:fs';

// Keep the notices with the fonts, cursors and Dawn artwork.
const fonts = import.meta.glob<string>('../assets/fonts/*/LICENSE', { query: '?raw', import: 'default', eager: true });
const licenses = [
  ...Object.values(fonts),
  readFileSync('public/cursors/LICENSE.txt', 'utf8'),
  'Starship Dawn · First Light and the terminal sunrise\nhttps://github.com/starbayhq/starship-dawn\n\n' +
    readFileSync('public/screens/starship-dawn-LICENSE.txt', 'utf8')
];

export const GET = () => new Response(licenses.join(`\n\n${'='.repeat(72)}\n\n`), { headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
