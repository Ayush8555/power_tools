// App smoke test (web build): retail and wholesale see their own price for #6468, a wholesaler books,
// a dealer waiting for approval sees no prices. Uses the demo logins from admin/scripts/seed-demo.mjs.
// APP_URL=http://localhost:8080/ node tests/app_smoke.cjs
const { chromium } = require('playwright');
const APP = process.env.APP_URL ?? 'http://localhost:8080/';
let problems = 0; const ok = (c, l, x = '') => { if (!c) problems++; console.log((c ? 'ok      ' : 'PROBLEM ') + l + (x ? '  ' + x : '')); };
async function texts(p) { return (await p.evaluate(() => [...document.querySelectorAll('flt-semantics [aria-label], flt-semantics')].map((e) => (e.getAttribute('aria-label') || e.textContent || '').trim()).filter(Boolean).join(' | '))).replace(/₹\s+/g, '₹'); }
async function tapRole(p, role, name, exact = false, nth = 0) { const l = p.getByRole(role, { name, exact }).nth(nth); for (let i = 0; i < 40; i++) { const bb = await l.boundingBox({ timeout: 250 }).catch(() => null); if (bb) { await p.mouse.click(bb.x + bb.width / 2, bb.y + bb.height / 2); return true; } await p.waitForTimeout(250); } return false; }
async function session(email, expect) {
  const b = await chromium.launch(); const ctx = await b.newContext({ viewport: { width: 440, height: 868 } }); const p = await ctx.newPage();
  const errs = []; p.on('pageerror', (e) => errs.push(e.message.slice(0, 120)));
  p.on('response', (r) => { if (r.status() >= 500 && r.url().includes(':8000')) errs.push(`http ${r.status()} ${r.url().slice(-60)}`); });
  await p.goto(APP, { waitUntil: 'networkidle' }); await p.waitForTimeout(3000);
  await p.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click()); await p.waitForTimeout(800);
  await tapRole(p, 'textbox', 'Email'); await p.keyboard.type(email, { delay: 20 });
  await tapRole(p, 'textbox', 'Password'); await p.keyboard.type('Madina2026', { delay: 20 });
  await tapRole(p, 'button', 'Sign in', true); await p.waitForTimeout(5000);
  for (const n of ['Not now', 'Close']) { if (await tapRole(p, 'button', n, true).catch(() => false)) await p.waitForTimeout(1500); }
  let t = await texts(p);
  if (expect.pending) {
    ok(!/₹/.test(t), `${email}: waiting dealer sees no prices`);
    ok(/approv|waiting|review/i.test(t), `${email}: waiting screen is shown`, t.slice(0, 120));
  } else {
    // Wait for the home screen, open search, wait for its text box before typing, then wait for the result
    // (a cold first load right after reset.sh used to lose the typed keys).
    for (let i = 0; i < 60 && !/Scan product QR/.test(await texts(p)); i++) await p.waitForTimeout(250);
    await p.mouse.click(180, 96);
    await tapRole(p, 'textbox', ''); await p.keyboard.type('6468', { delay: 60 });
    for (let i = 0; i < 40; i++) { t = await texts(p); if (/#6468|6468/.test(t) && /₹/.test(t.split('6468').slice(1).join(''))) break; await p.waitForTimeout(250); }
    await p.waitForTimeout(500); t = await texts(p);
    ok(t.includes(expect.price), `${email}: search #6468 shows ${expect.price}`, (t.match(/₹[\d,.]+/g) || []).slice(0, 4).join(' '));
    ok(!expect.notPrice || !t.includes(expect.notPrice), `${email}: does not show ${expect.notPrice}`);
    if (expect.book) {
      ok(await tapRole(p, 'button', 'Add', true), `${email}: add to cart`); await p.waitForTimeout(1500);
      await p.goto(APP + '#/cart').catch(() => {}); await p.waitForTimeout(1200);
      if (!(await tapRole(p, 'button', 'Cart', false))) { await p.goto(APP); }
      await p.waitForTimeout(2000); t = await texts(p);
      ok(/Place Booking/i.test(t), `${email}: cart opens with Place Booking`, t.slice(0, 100));
      await tapRole(p, 'button', 'Place Booking'); await p.waitForTimeout(1200); await tapRole(p, 'button', 'Place Booking', true); await p.waitForTimeout(3500);
      t = await texts(p); ok(/Booking placed/i.test(t), `${email}: booking placed`, t.slice(0, 160));
      ok(t.includes(expect.price.replace(/\.\d+$/, '')) || /₹/.test(t), `${email}: booking shows the amount`);
    }
  }
  ok(errs.length === 0, `${email}: no app crash or server error`, errs.join('; '));
  await b.close();
}
(async () => {
  await session('retail@madina.demo', { price: '₹1,487', notPrice: '₹1,189' });
  await session('wholesale@madina.demo', { price: '₹1,189', notPrice: '₹1,487', book: true });
  await session('newdealer@madina.demo', { pending: true });
  console.log(problems ? `${problems} problem(s)` : 'app smoke: no problems'); process.exit(problems ? 1 : 0);
})();
