// App icon, adaptive-icon foreground and native splash mark from one HTML mark.
// Usage: NODE_PATH=$(npm root -g) node design/brand.mjs
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import fs from 'node:fs';
import path from 'node:path';
const here = path.dirname(new URL(import.meta.url).pathname);
const app = path.join(here, '..', 'app');
const font = 'data:font/ttf;base64,' + fs.readFileSync(path.join(app, 'assets/fonts/BigShouldersDisplay-ExtraBold.ttf')).toString('base64');

// size: canvas px, bg: background or null, scale: mark size relative to canvas, radius: corner (legacy icon)
const mark = (size, bg, scale, radius = 0) => `<html><head><style>
@font-face{font-family:BS;src:url('${font}')}
body{margin:0;width:${size}px;height:${size}px;display:flex;align-items:center;justify-content:center;
background:${bg ?? 'transparent'};border-radius:${radius}px;overflow:hidden}
.m{display:flex;flex-direction:column;align-items:center;width:${size * scale}px}
.l{font:800 ${size * scale * 0.86}px/0.8 BS;color:#F2E2C8;letter-spacing:-${size * scale * 0.01}px}
.b{margin-top:${size * scale * 0.06}px;width:${size * scale * 0.7}px;height:${size * scale * 0.075}px;background:#C2410C}
.t{white-space:nowrap;margin-top:${size * scale * 0.05}px;font:800 ${size * scale * 0.15}px/1 BS;color:#E8773F;letter-spacing:${size * scale * 0.02}px}
</style></head><body><div class="m"><div class="l">M</div><div class="b"></div><div class="t">POWER TOOLS</div></div></body></html>`;

const browser = await chromium.launch();
const page = await browser.newPage();
async function shot(html, size, file, transparent) {
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(html);
  await page.evaluate(() => document.fonts.ready);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  await page.screenshot({ path: file, omitBackground: transparent });
}
const res = path.join(app, 'android/app/src/main/res');
const dens = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };
for (const [d, k] of Object.entries(dens)) {
  const s = Math.round(48 * k);
  await shot(mark(s, '#16130E', 0.62, s * 0.2), s, `${res}/mipmap-${d}/ic_launcher.png`, true);
  const f = Math.round(108 * k);
  await shot(mark(f, null, 0.42), f, `${res}/mipmap-${d}/ic_launcher_foreground.png`, true);
}
fs.mkdirSync(`${res}/mipmap-anydpi-v26`, { recursive: true });
fs.writeFileSync(`${res}/mipmap-anydpi-v26/ic_launcher.xml`, `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/splash_bg"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
`);
await shot(mark(288, null, 0.8), 288, path.join(app, 'assets/images/splash_mark.png'), true);
await shot(mark(1024, '#16130E', 0.6), 1024, path.join(app, 'assets/images/app_icon_1024.png'), false);
await shot(mark(512, '#16130E', 0.6), 512, path.join(here, 'play_icon_512.png'), false);
await browser.close();
console.log('done');
