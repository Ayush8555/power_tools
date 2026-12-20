// Panel security checks from attack round 1 (A9 open redirect, A12 CSV formulas, A19 headers/CSP).
// ADMIN_URL=http://localhost:3000 [API_URL=http://localhost:8000 ANON_KEY=...] node tests/security_admin.cjs
// (API_URL/ANON_KEY let the PDF check make a challan on a fresh database)
// Unit part runs the real admin/lib code (compiled with the admin's TypeScript); browser part signs in with
// hostile ?next= values and checks the panel never leaves its own origin.
const fs = require('fs');
const path = require('path');
const ts = require(path.join(__dirname, '../admin/node_modules/typescript'));
const { chromium } = require('playwright');
const BASE = process.env.ADMIN_URL ?? 'http://localhost:3000';
const PW = process.env.DEMO_PASSWORD ?? 'Madina2026';

let pass = 0, fail = 0;
const ok = (c, label, extra = '') => { if (c) { pass++; console.log('ok    ' + label); } else { fail++; console.log('FAIL  ' + label + (extra ? '  ' + extra : '')); } };
const load = (file) => {
  const src = fs.readFileSync(path.join(__dirname, '../admin', file), 'utf8');
  const js = ts.transpileModule(src, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
  const m = { exports: {} }; new Function('module', 'exports', 'require', js)(m, m.exports, require); return m.exports;
};

(async () => {
  console.log('=== safeNext (A9)');
  const { safeNext } = load('lib/safe-next.ts');
  const O = 'http://localhost:3000';
  for (const bad of ['//evil.example/', '/\\evil.example/', '/%5Cevil.example/', '/%2F/evil.example/', '/\t/evil.example/', '/%09/evil.example/',
    '/%0a/evil.example', 'https://evil.example/', 'javascript:alert(1)', ' /orders', '\\\\evil.example', '/%2f%2fevil.example',
    // dot segments that resolve to "//host" (verifier round 1)
    '/.//evil.example/', '/a/..//evil.example', '/%2e//evil.example', '/..//evil.example', '/%2e%2e//evil.example']) {
    ok(safeNext(bad, O) === '/', `next=${JSON.stringify(bad)} goes to /`, safeNext(bad, O));
  }
  ok(safeNext('/orders?tab=open#x', O) === '/orders?tab=open#x', 'a normal panel path is kept');
  ok(safeNext(null, O) === '/', 'no next goes to /');

  console.log('\n=== CSV cells (A12)');
  const { csvCell } = load('lib/excel.ts');
  ok(csvCell('=HYPERLINK("http://x","y")').startsWith(`"'=`), 'a formula typed as a name is not run by Excel');
  for (const v of ['+1+1', '-2+3', '@SUM(A1)', '\t=1', '\r=1']) ok(/^"?'/.test(csvCell(v)), `text starting with ${JSON.stringify(v[0])} gets a quote`);
  ok(csvCell(-5) === '-5' && csvCell(12.5) === '12.5', 'numbers (also negative) stay numbers');
  ok(csvCell('a,b') === '"a,b"' && csvCell('say "hi"') === '"say ""hi"""', 'commas and quotes are escaped');

  console.log('\n=== Sign-in redirect in the browser (A9)');
  const b = await chromium.launch();
  const tryNext = async (next) => {
    const ctx = await b.newContext(); const p = await ctx.newPage();
    await p.goto(`${BASE}/login?next=${next}`, { waitUntil: 'networkidle' }); await p.waitForTimeout(800);
    await p.fill('input[type=email]', 'manager@madina.demo'); await p.fill('input[type=password]', PW);
    await Promise.all([p.waitForURL((u) => !u.pathname.startsWith('/login'), { timeout: 15000 }).catch(() => {}), p.click('button[type=submit]')]);
    await p.waitForTimeout(1500);
    const u = new URL(p.url()); await ctx.close(); return u;
  };
  for (const next of ['/%5C127.0.0.1:8025/', '//127.0.0.1:8025/', '/%09/127.0.0.1:8025/', 'http://127.0.0.1:8025/', '%2F%2F127.0.0.1:8025', '/.//127.0.0.1:8025/', '/%2e%2e//127.0.0.1:8025/']) {
    const u = await tryNext(next);
    ok(u.origin === new URL(BASE).origin, `sign-in with next=${next} stays on the panel`, u.href);
  }
  const u = await tryNext(encodeURIComponent('/orders?tab=x'));
  ok(u.pathname === '/orders', 'sign-in with next=/orders goes to the orders page', u.href);


  console.log('\n=== Challan PDF works under the CSP (verifier round 1: @react-pdf needs wasm + a data: fetch)');
  {
    const ctx = await b.newContext({ acceptDownloads: true }); const p = await ctx.newPage(); const csp = [];
    p.on('console', (m) => { if (/Content Security Policy|Fetch API cannot load data:/i.test(m.text())) csp.push(m.text().slice(0, 160)); });
    await p.goto(`${BASE}/login?next=/challans`, { waitUntil: 'networkidle' }); await p.waitForTimeout(800);
    await p.fill('input[type=email]', 'manager@madina.demo'); await p.fill('input[type=password]', PW);
    await Promise.all([p.waitForURL((u) => u.pathname.startsWith('/challans'), { timeout: 15000 }).catch(() => {}), p.click('button[type=submit]')]);
    await p.waitForTimeout(1500);
    let btn = p.locator('main button[aria-label="Download"]').first();
    if (!(await btn.count()) && process.env.API_URL && process.env.ANON_KEY) {
      // fresh database: make one manager challan through the API (free item, hidden from the customer)
      const A = process.env.API_URL, K = process.env.ANON_KEY;
      const tok = (await (await fetch(`${A}/auth/v1/token?grant_type=password`, { method: 'POST', headers: { apikey: K, 'content-type': 'application/json' }, body: JSON.stringify({ email: 'manager@madina.demo', password: PW }) })).json()).access_token;
      const h = { apikey: K, authorization: `Bearer ${tok}`, 'content-type': 'application/json' };
      const [c] = await (await fetch(`${A}/rest/v1/customers?select=id&status=eq.active&limit=1`, { headers: h })).json();
      await fetch(`${A}/rest/v1/rpc/generate_challan`, { method: 'POST', headers: h, body: JSON.stringify({ p_customer: c.id, p_booking_ids: [], p_items: [{ code: 'TEST', name: 'CSP test item', qty: 1, rate: 1 }], p_date: null, p_transport: null, p_vehicle: null, p_lr: null, p_notes: 'security_admin.cjs', p_visible: false }) });
      await p.reload({ waitUntil: 'networkidle' }); await p.waitForTimeout(1000); btn = p.locator('main button[aria-label="Download"]').first();
    }
    if (!(await btn.count())) ok(false, 'a challan exists to test the PDF (run api_e2e.mjs first or make one)');
    else {
      const [d] = await Promise.all([p.waitForEvent('download', { timeout: 20000 }).catch(() => null), btn.click()]);
      ok(!!d && /\.pdf$/.test(d.suggestedFilename()), 'the challan PDF downloads', d ? d.suggestedFilename() : 'no download');
      ok(csp.length === 0, 'no CSP errors while making the PDF', csp.join(' | '));
    }
    await ctx.close();
  }

  console.log('\n=== Headers (A19)');
  for (const pth of ['/login', '/privacy', '/delete-account']) {
    const r = await fetch(BASE + pth);
    const csp = r.headers.get('content-security-policy') ?? '';
    ok(r.status === 200 && /frame-ancestors 'none'/.test(csp) && /default-src 'self'/.test(csp), `${pth} has a CSP`);
    ok(/max-age=/.test(r.headers.get('strict-transport-security') ?? '') && r.headers.get('x-frame-options') === 'DENY', `${pth} has HSTS and X-Frame-Options`);
  }
  await b.close();
  console.log(`\n${pass} passed, ${fail} failed`);
  process.exit(fail ? 1 : 0);
})();
