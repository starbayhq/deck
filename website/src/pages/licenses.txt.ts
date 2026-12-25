import { readFileSync } from 'node:fs';

// The Open Font License has to travel with the fonts, and the MIT License with the cursors.
const fonts = import.meta.glob<string>('../assets/fonts/*/LICENSE', { query: '?raw', import: 'default', eager: true });
const licenses = [...Object.values(fonts), readFileSync('public/cursors/LICENSE.txt', 'utf8')];

export const GET = () => new Response(licenses.join(`\n\n${'='.repeat(72)}\n\n`), { headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
