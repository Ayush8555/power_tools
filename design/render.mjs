// Rasterise design/illustrations/*.svg -> supabase/seed-media/*.png (600 px, transparent) and a contact sheet.
// Usage: node design/render.mjs   (uses the pre-installed Chromium via Playwright)
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import fs from 'node:fs';
import path from 'node:path';
const here = path.dirname(new URL(import.meta.url).pathname);
const src = path.join(here, 'illustrations');
const out = path.join(here, '..', 'supabase', 'seed-media');
fs.mkdirSync(out, { recursive: true });
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 600, height: 600 } });
const files = fs.readdirSync(src).filter((f) => f.endsWith('.svg')).sort();
for (const f of files) {
  const svg = fs.readFileSync(path.join(src, f), 'utf8');
  await page.setContent(`<html><body style="margin:0;background:transparent">${svg.replace('<svg ', '<svg width="600" height="600" ')}</body></html>`);
  await page.screenshot({ path: path.join(out, f.replace('.svg', '.png')), omitBackground: true });
}
const tiles = files.map((f) => `<div style="background:#E1D4BC;border-radius:10px;padding:4px;text-align:center;font:11px sans-serif">${fs.readFileSync(path.join(src, f), 'utf8').replace('<svg ', '<svg width="140" height="140" ')}<br>${f}</div>`).join('');
await page.setViewportSize({ width: 1200, height: 900 });
await page.setContent(`<body style="margin:0;background:#E9DFCC;display:grid;grid-template-columns:repeat(8,1fr);gap:8px;padding:8px">${tiles}</body>`);
await page.screenshot({ path: process.argv[2] || path.join(here, 'sheet.png'), fullPage: true });
await browser.close();
console.log('rendered', files.length);
