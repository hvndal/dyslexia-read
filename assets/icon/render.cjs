#!/usr/bin/env node
// Renders an SVG to a 1024x1024 PNG with headless Chromium (Playwright).
//   node render.cjs <input.svg> <output.png> [light|dark|tinted] [size]
// "dark" and "tinted" restyle the same geometry by overriding the CSS classes the SVG defines.
// Run through render.sh, which sets NODE_PATH and PLAYWRIGHT_BROWSERS_PATH and then flattens
// the screenshot to an opaque sRGB PNG (finalize.py).
const fs = require('fs');
const { chromium } = require('playwright');

const [, , inFile, outFile, variant = 'light', sizeArg = '1024'] = process.argv;
if (!inFile || !outFile) {
  console.error('usage: render.cjs <input.svg> <output.png> [light|dark|tinted] [size]');
  process.exit(2);
}
const size = parseInt(sizeArg, 10);

// Palette overrides per variant. Keys are the CSS classes the SVG defines; each value says which
// paint property the class carries (the page outlines and text lines are strokes, the ground and
// band are fills), so an override can never force a fill onto an outline.
// "light" is the SVG's own default and needs no override (keep the two in step).
const LIGHT = { bg: { fill: '#FBF8F0' }, band: { fill: '#DACDAE' }, ink: { stroke: '#3A2A1A' }, dim: { stroke: '#C9BDA0' }, edge: { stroke: '#E6DCC2' } };
// `edge` (the faint tile outline) is a light-icon-only feature: 'none' keeps the dark and tinted PNGs exactly as before.
const DARK  = { bg: { fill: '#2A2622' }, band: { fill: '#47403A' }, ink: { stroke: '#EDE5D3' }, dim: { stroke: '#6A6054' }, edge: { stroke: 'none' } };
function gray(hex) {
  if (!hex.startsWith('#')) return hex;   // 'none' stays 'none'
  const n = parseInt(hex.slice(1), 16);
  const r = (n >> 16) & 255, g = (n >> 8) & 255, b = n & 255;
  const y = Math.round(0.2126 * r + 0.7152 * g + 0.0722 * b);
  const h = y.toString(16).padStart(2, '0').toUpperCase();
  return '#' + h + h + h;
}
// Tinted is the DARK look in Rec. 709 luma greys, NOT the light look: iOS tints by luminance
// (lighter = more tint), so a cream ground would turn into a solid tinted slab.
const TINTED = Object.fromEntries(Object.entries(DARK).map(([k, d]) =>
  [k, Object.fromEntries(Object.entries(d).map(([prop, v]) => [prop, gray(v)]))]));
const palettes = { light: null, dark: DARK, tinted: TINTED };
if (!(variant in palettes)) { console.error('unknown variant ' + variant); process.exit(2); }

let svg = fs.readFileSync(inFile, 'utf8').replace(/<\?xml[^>]*\?>/, '').replace(/<!--[\s\S]*?-->/g, '');
const pal = palettes[variant];
if (pal) {
  const css = Object.entries(pal).map(([k, d]) =>
    `.${k}{` + Object.entries(d).map(([prop, v]) => `${prop}:${v} !important`).join(';') + '}').join('');
  svg = svg.replace('</svg>', `<style>${css}</style></svg>`);
}
const html = `<!doctype html><html><head><meta charset="utf-8"><style>
html,body{margin:0;padding:0;background:#000}
svg{display:block;width:${size}px;height:${size}px}
</style></head><body>${svg}</body></html>`;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: size, height: size }, deviceScaleFactor: 1 });
  await page.setContent(html, { waitUntil: 'load' });
  await page.screenshot({ path: outFile, clip: { x: 0, y: 0, width: size, height: size }, omitBackground: false });
  await browser.close();
  console.log(`rendered ${inFile} [${variant}] -> ${outFile} (${size}x${size})`);
})().catch((e) => { console.error(e); process.exit(1); });
