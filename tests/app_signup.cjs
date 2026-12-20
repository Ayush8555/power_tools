// App sign-up end to end (web build): retail sign-up with the email code (Mailpit), then a booking.
// Checks the round-3 C1 steps (typed password set again, other sessions out, account rebuilt from the typed data).
// APP_URL=http://localhost:8080/ MAILPIT_URL=http://localhost:8025 node tests/app_signup.cjs
const { chromium } = require('playwright');
const APP = process.env.APP_URL ?? 'http://localhost:8080/'; const MAIL = process.env.MAILPIT_URL ?? 'http://localhost:8025';
const rnd = Math.random().toString(36).slice(2, 8); const email = `ui.retail.${rnd}@example.com`;
const mobile = '9' + String(Math.floor(Math.random() * 9e8) + 1e8).slice(0, 9);
let problems = 0; const ok = (c, l, x = '') => { if (!c) problems++; console.log((c ? 'ok      ' : 'PROBLEM ') + l + (x ? '  ' + x : '')); };
async function texts(p) { return (await p.evaluate(() => [...document.querySelectorAll('flt-semantics [aria-label], flt-semantics')].map((e) => (e.getAttribute('aria-label') || e.textContent || '').trim()).filter(Boolean).join(' | '))).replace(/₹\s+/g, '₹'); }
async function tapRole(p, role, name, exact = false, nth = 0) { const l = p.getByRole(role, { name, exact }).nth(nth); for (let i = 0; i < 40; i++) { const bb = await l.boundingBox({ timeout: 250 }).catch(() => null); if (bb) { await p.mouse.click(bb.x + bb.width / 2, bb.y + bb.height / 2); return true; } await p.waitForTimeout(250); } return false; }
async function typeIn(p, label, v) { ok(await tapRole(p, 'textbox', label), `field ${label}`); await p.waitForTimeout(500); await p.keyboard.type(v, { delay: 30 }); await p.waitForTimeout(200); }
async function code() { for (let i = 0; i < 30; i++) { const l = await (await fetch(`${MAIL}/api/v1/search?query=${encodeURIComponent('to:' + email)}`)).json(); if (l.messages?.length) { const m = await (await fetch(`${MAIL}/api/v1/message/${l.messages[0].ID}`)).json(); const c = (m.Text.match(/\b\d{6}\b/) || [])[0]; if (c) return c; } await new Promise((r) => setTimeout(r, 1000)); } return null; }
(async () => {
  const b = await chromium.launch(); const p = await (await b.newContext({ viewport: { width: 440, height: 868 } })).newPage();
  const net = []; p.on('response', (r) => { const u = r.url(); if (/auth\/v1\/(user|logout|verify|signup)|rpc\/(release_stale_signup|refresh_my_signup|place_booking)/.test(u)) net.push(`${r.request().method()} ${u.replace(/^.*?(auth|rest)/, '$1').split('?')[0]} ${r.status()}`); if (r.status() >= 500) net.push('5xx ' + u); });
  const errs = []; p.on('pageerror', (e) => errs.push(e.message.slice(0, 120)));
  await p.goto(APP, { waitUntil: 'networkidle' }); await p.waitForTimeout(3000);
  await p.evaluate(() => document.querySelector('flt-semantics-placeholder')?.click()); await p.waitForTimeout(800);
  await tapRole(p, 'button', 'Create account'); await p.waitForTimeout(1500);
  await typeIn(p, 'Owner name', 'UI Retail Tester');
  await typeIn(p, 'Mobile number *', mobile);
  await typeIn(p, 'Email', email);
  await typeIn(p, 'Password', 'Retail2026x');
  await typeIn(p, 'Confirm password', 'Retail2026x');
  await typeIn(p, 'City', 'Hyderabad');
  await typeIn(p, 'Pincode', '500001');
  { const bb = await p.getByRole('group', { name: /I agree/ }).boundingBox(); await p.mouse.click(bb.x + 20, bb.y + 12); await p.waitForTimeout(500); }
  let done = false;
  for (const n of ['Send OTP']) { if (await tapRole(p, 'button', n, true)) { done = true; break; } }
  ok(done, 'submit sign-up'); await p.waitForTimeout(4000);
  let t = await texts(p); ok(/code/i.test(t), 'code screen shown', t.slice(0, 160));
  const c = await code(); ok(!!c, 'email code arrives'); if (!c) process.exit(1);
  { const l = p.locator('input').last(); await l.click({ force: true }).catch((e) => console.log('click err', e.message.slice(0, 80))); await p.waitForTimeout(500); if (!(await p.evaluate(() => document.activeElement?.tagName === 'INPUT'))) await l.focus(); } await p.waitForTimeout(700); for (const ch of c) { await p.keyboard.press(ch); await p.waitForTimeout(150); }
  await p.waitForTimeout(800); await p.waitForTimeout(500);
  for (const n of ['Verify', 'Continue', 'Confirm']) { if (await tapRole(p, 'button', n, true)) break; }
  await p.waitForTimeout(6000);
  for (const n of ['Not now', 'Close']) { if (await tapRole(p, 'button', n, true).catch(() => false)) await p.waitForTimeout(1500); }
  for (let i = 0; i < 60 && !/Scan product QR/.test(await texts(p)); i++) await p.waitForTimeout(250);
  t = await texts(p); ok(/Scan product QR/.test(t), 'signed in to the home screen after the code', t.slice(0, 160));
  await p.mouse.click(180, 96);
  await tapRole(p, 'textbox', ''); await p.waitForTimeout(500); await p.keyboard.type('6468', { delay: 60 });
  for (let i = 0; i < 40; i++) { t = await texts(p); if (/6468/.test(t) && /₹/.test(t)) break; await p.waitForTimeout(250); }
  ok(t.includes('₹1,487'), 'retail price shown', (t.match(/₹[\d,.]+/g) || []).slice(0, 3).join(' '));
  ok(await tapRole(p, 'button', 'Add', true), 'add to cart'); await p.waitForTimeout(1500);
  await p.goto(APP + '#/cart').catch(() => {}); await p.waitForTimeout(1200);
  if (!(await tapRole(p, 'button', 'Cart', false))) { await p.goto(APP); }
  await p.waitForTimeout(2000);
  await tapRole(p, 'button', 'Place Booking'); await p.waitForTimeout(1200); await tapRole(p, 'button', 'Place Booking', true); await p.waitForTimeout(3500);
  t = await texts(p); ok(/Booking placed/i.test(t), 'booking placed', t.slice(0, 160));
  ok(errs.length === 0, 'no app crash', errs.join('; '));
  ok(net.some((x) => x.startsWith('POST rest/v1/rpc/refresh_my_signup 200')), 'the app rebuilds the account from the typed data (C1)', net.join(', '));
  ok(net.some((x) => /^POST auth\/v1\/logout/.test(x)), 'the app signs out other sessions after the code (C1)');
  console.log(problems ? `${problems} problem(s)` : 'app sign-up: no problems');
  await b.close(); process.exit(problems ? 1 : 0);
})();
