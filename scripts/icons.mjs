// Regenerates the app icons in public/ from one mark: the landing page's pulse line (lucide "activity"),
// ink on graphite. Needs rsvg-convert (brew install librsvg). Run: node scripts/icons.mjs
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';

const BG = '#0F1011';
const INK = '#EDEDEF';
const PULSE = 'M22 12h-2.48a2 2 0 0 0-1.93 1.46l-2.35 8.36a.25.25 0 0 1-.48 0L9.24 2.18a.25.25 0 0 0-.48 0l-2.35 8.36A2 2 0 0 1 4.49 12H2';

// `scale` is the share of the canvas the 24-unit glyph spans: maskable icons keep it inside the 80% safe circle.
const icon = (glyph, { scale, radius = 0, stroke = 2 }) => {
  const s = (512 * scale) / 24;
  const o = (512 - 24 * s) / 2;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <rect width="512" height="512" rx="${radius}" fill="${BG}"/>
  <g transform="translate(${o} ${o}) scale(${s})" fill="none" stroke="${INK}" stroke-width="${stroke}" stroke-linecap="round" stroke-linejoin="round">${glyph}</g>
</svg>`;
};

const pulse = `<path d="${PULSE}"/>`;
const drop = '<path d="M12 2.7c-3 3.6-6 7.2-6 10.8a6 6 0 0 0 12 0c0-3.6-3-7.2-6-10.8z"/>';
const fork = '<path d="M7 2v9a2 2 0 0 0 2 2v9M5 2v6M9 2v6M17 22V2c-2.2 0-4 2.7-4 6v5h4"/>';
const syringe = '<path d="m18 2 4 4M17 7l3-3M19 9 8.7 19.3a2.4 2.4 0 0 1-3.4 0l-.6-.6a2.4 2.4 0 0 1 0-3.4L15 5M9 11l4 4M5 19l-3 3M14 4l6 6"/>';

const out = (name, svg, size) => {
  const file = `public/${name}`;
  if (name.endsWith('.svg')) return writeFileSync(file, svg);
  execFileSync('rsvg-convert', ['-w', String(size), '-h', String(size), '-o', file], { input: svg });
};

out('favicon.svg', icon(pulse, { scale: 0.62, radius: 112, stroke: 2.4 }));
out('icons/icon-192.png', icon(pulse, { scale: 0.6 }), 192);
out('icons/icon-512.png', icon(pulse, { scale: 0.6 }), 512);
out('icons/icon-maskable-192.png', icon(pulse, { scale: 0.5 }), 192);
out('icons/icon-maskable-512.png', icon(pulse, { scale: 0.5 }), 512);
out('icons/icon-apple-180.png', icon(pulse, { scale: 0.56 }), 180);
out('icons/shortcut-glucose.png', icon(drop, { scale: 0.56, radius: 112 }), 96);
out('icons/shortcut-meal.png', icon(fork, { scale: 0.56, radius: 112 }), 96);
out('icons/shortcut-insulin.png', icon(syringe, { scale: 0.56, radius: 112 }), 96);
