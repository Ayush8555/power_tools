// Panel smoke test: signs in as the demo owner, manager and dispatch staff, opens every page,
// and fails on console errors, failed API calls, error boxes, or a page shown to the wrong role.
// ADMIN_URL=http://localhost:3000 DETAIL=/orders/<id>,/customers/<id>,/products/<id> node tests/admin_smoke.cjs
const { chromium } = require('playwright');
const NAV = [['/', 'manager'], ['/requests', 'manager'], ['/orders', 'any'], ['/customers', 'manager'], ['/stock', 'any'], ['/products', 'manager'], ['/categories', 'manager'], ['/price-categories', 'manager'], ['/challans', 'any'], ['/pending', 'any'], ['/home-banners', 'manager'], ['/reminders', 'manager'], ['/notifications', 'manager'], ['/coupons', 'manager'], ['/help', 'any'], ['/reports', 'manager'], ['/admins', 'owner'], ['/settings', 'owner'], ['/activity', 'manager'], ['/settings/deletion', 'manager'], ['/challans/new', 'any'], ['/privacy', 'any'], ['/terms', 'any'], ['/delete-account', 'any']];
const rank = { dispatch: 0, manager: 1, owner: 2 }; const need = { any: 0, manager: 1, owner: 2 };
const BASE = process.env.ADMIN_URL ?? 'http://localhost:3000';
(async () => {
  const b = await chromium.launch(); let problems = 0;
  for (const role of ['owner', 'manager', 'dispatch']) {
    const ctx = await b.newContext({ viewport: { width: 1440, height: 900 } }); const p = await ctx.newPage();
    let errs = [];
    // CSP violations always count, even for realtime sockets (A19)
    p.on('console', (m) => { const x = m.text(); if (m.type() === 'error' && (/Content Security Policy/i.test(x) || !/WebSocket|realtime|favicon|ERR_TUNNEL|Failed to load resource/.test(x))) errs.push('console: ' + x.slice(0, 140)); });
    p.on('pageerror', (e) => errs.push('pageerror: ' + e.message.slice(0, 140)));
    p.on('response', (r) => { const u = r.url(); if (r.status() >= 400 && u.includes(':8000/') && !u.includes('/realtime/')) errs.push(`http ${r.status()} ${r.request().method()} ${u.replace(/^.*:8000/, '').slice(0, 110)}`); });
    await p.goto(BASE + '/login', { waitUntil: 'networkidle' }); await p.waitForTimeout(1500); await p.fill('input[type=email]', `${role}@madina.demo`); await p.fill('input[type=password]', 'Madina2026');
    await Promise.all([p.waitForURL((u) => !u.pathname.startsWith('/login'), { timeout: 15000 }), p.click('button[type=submit]')]);
    // detail pages
    const extra = [];
    for (const [list, sel] of [['/orders', 'a[href^="/orders/"]'], ['/customers', 'a[href^="/customers/"]'], ['/products', 'a[href^="/products/"]'], ['/challans', 'a[href^="/challans/"]']]) extra.push([list, sel]);
    const pages = NAV.map(([h, n]) => [h, n]);
    for (const [h, n] of pages) {
      errs = [];
      await p.goto(BASE + h, { waitUntil: 'networkidle' }).catch((e) => errs.push('goto ' + e.message.slice(0, 80)));
      await p.waitForTimeout(500);
      const body = await p.locator('main, body').first().innerText().catch(() => '');
      const allowed = rank[role] >= need[n];
      const url = new URL(p.url()).pathname;
      const errBox = /something went wrong|could not load|error:/i.test(body) ? 'ERRORBOX ' : '';
      const leak = !allowed && url === h && body.length > 200 && !/not allowed|no access|permission|only the owner|only owners|managers only/i.test(body);
      const bad = errs.length || errBox || (allowed && url !== h) || leak;
      if (bad) problems++;
      console.log(`${bad ? 'PROBLEM' : 'ok     '} ${role.padEnd(8)} ${h.padEnd(20)} ${allowed ? 'allowed' : 'blocked'} -> ${url}${errBox ? ' ' + errBox : ''}${leak ? ' (page shown to a role that should not see it)' : ''}`);
      errs.slice(0, 4).forEach((e) => console.log('          ' + e));
    }
    for (const d of (process.env.DETAIL ?? '').split(',').filter(Boolean)) {
      const okRole = role !== 'dispatch' || d.startsWith('/orders/') || d.startsWith('/challans/');
      errs = []; await p.goto(BASE + d, { waitUntil: 'networkidle' }); await p.waitForTimeout(800);
      const body = await p.locator('main').innerText().catch(() => '');
      const denied = /not allowed/i.test(body); const errBox = /something went wrong|could not load/i.test(body);
      const bad = errs.length || errBox || (okRole === denied); if (bad) problems++;
      console.log(`${bad ? 'PROBLEM' : 'ok     '} ${role.padEnd(8)} ${d.padEnd(52)} ${okRole ? 'allowed' : 'blocked'}${denied ? ' (no access shown)' : ''}`); errs.slice(0, 4).forEach((e) => console.log('          ' + e));
    }
    for (const [list, sel] of extra) {
      if (role === 'dispatch' && !['/orders', '/challans'].includes(list)) continue;
      await p.goto(BASE + list, { waitUntil: 'networkidle' }); const href = await p.locator(sel).first().getAttribute('href').catch(() => null);
      if (!href) { console.log(`skip    ${role.padEnd(8)} ${list}/[id] (no row link)`); continue; }
      errs = []; await p.goto(BASE + href, { waitUntil: 'networkidle' }); await p.waitForTimeout(500);
      const body = await p.locator('body').innerText(); const errBox = /something went wrong|could not load/i.test(body);
      const bad = errs.length || errBox; if (bad) problems++;
      console.log(`${bad ? 'PROBLEM' : 'ok     '} ${role.padEnd(8)} ${href}`); errs.slice(0, 4).forEach((e) => console.log('          ' + e));
    }
    await ctx.close();
  }
  console.log(problems ? `${problems} problem(s)` : 'admin smoke: no problems'); await b.close(); process.exit(problems ? 1 : 0);
})();
