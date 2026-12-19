// End-to-end and security checks over HTTP, the way the app and the panel talk to the server.
// Local:  API_URL=http://127.0.0.1:8000 ANON_KEY=... SERVICE_KEY=... JWT_SECRET=... node supabase/tests/api_e2e.mjs
// Needs the demo staff logins (admin/scripts/seed-demo.mjs) and a mail catcher (Mailpit) for sign-up codes.
// Creates two new customers with random emails; safe to run again. Do not run against the live shop.
import crypto from 'node:crypto';

const API = process.env.API_URL ?? 'http://127.0.0.1:8000';
const ANON = process.env.ANON_KEY;
const SERVICE = process.env.SERVICE_KEY;          // only used to double-check results, never sent as a user
const SECRET = process.env.JWT_SECRET;            // optional: lets us test an expired but correctly signed token
const MAIL = process.env.MAILPIT_URL ?? 'http://127.0.0.1:8025';
const PANEL = process.env.ADMIN_URL ?? 'http://127.0.0.1:3000';
const PW = process.env.DEMO_PASSWORD ?? 'Madina2026';
if (!ANON) { console.error('ANON_KEY is required'); process.exit(2); }

let pass = 0, fail = 0;
const ok = (cond, label, extra = '') => { if (cond) { pass++; console.log('ok    ' + label); } else { fail++; console.log('FAIL  ' + label + (extra ? '  ' + extra : '')); } };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function call(method, path, { token, body, headers = {} } = {}) {
  const r = await fetch(API + path, {
    method,
    headers: { apikey: ANON, 'content-type': 'application/json', ...(token ? { authorization: 'Bearer ' + token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await r.text(); let json = null; try { json = JSON.parse(text); } catch { /* not json */ }
  return { status: r.status, json, text };
}
const rpc = (fn, args, token) => call('POST', '/rest/v1/rpc/' + fn, { token, body: args ?? {} });
const svc = async (path) => { if (!SERVICE) return null; const r = await fetch(API + path, { headers: { apikey: SERVICE, authorization: 'Bearer ' + SERVICE } }); return r.json(); };
const b64 = (o) => Buffer.from(typeof o === 'string' ? o : JSON.stringify(o)).toString('base64url');
const jwt = (payload, secret, alg = 'HS256') => {
  const head = b64({ alg, typ: 'JWT' }) + '.' + b64(payload);
  return alg === 'none' ? head + '.' : head + '.' + crypto.createHmac('sha256', secret).update(head).digest('base64url');
};
async function login(email) {
  const r = await call('POST', '/auth/v1/token?grant_type=password', { body: { email, password: PW } });
  return r.json?.access_token ?? null;
}
async function otpFor(email) {
  for (let i = 0; i < 30; i++) {
    const l = await (await fetch(`${MAIL}/api/v1/search?query=${encodeURIComponent('to:' + email)}`)).json();
    if (l.messages?.length) {
      const m = await (await fetch(`${MAIL}/api/v1/message/${l.messages[0].ID}`)).json();
      const code = (m.Text.match(/\b\d{6}\b/) || [])[0]; if (code) return code;
    }
    await sleep(1000);
  }
  return null;
}
const rnd = crypto.randomBytes(3).toString('hex');
const phone = () => '9' + String(crypto.randomInt(100000000, 999999999)).padStart(9, '1');

// ---------------------------------------------------------------- 1. without signing in
console.log('\n=== 1. Not signed in');
for (const t of ['customers', 'bookings', 'products', 'product_prices', 'settings', 'admins', 'audit_log', 'device_tokens']) {
  const r = await call('GET', `/rest/v1/${t}?select=*&limit=1`);
  ok(r.status >= 400 || (Array.isArray(r.json) && r.json.length === 0), `anon cannot read ${t}`, `${r.status} ${r.text.slice(0, 80)}`);
}
{
  const r = await rpc('search_products', { q: 'drill', lim: 5, off: 0 });
  ok(r.status >= 400, 'anon cannot search products', String(r.status));
  const s = await rpc('public_settings');
  ok(s.status === 200 && s.json?.shop_name && !('owner_email' in s.json), 'public settings work and hide private keys');
  const w = await call('POST', '/rest/v1/customers', { body: { owner_name: 'x', phone: '9876501234', type: 'wholesale', status: 'active' } });
  ok(w.status >= 400, 'anon cannot insert a customer', String(w.status));
}

// ---------------------------------------------------------------- 2. forged and broken tokens
console.log('\n=== 2. Forged tokens');
{
  const now = Math.floor(Date.now() / 1000);
  const fake = { sub: crypto.randomUUID(), role: 'service_role', aud: 'authenticated', exp: now + 3600 };
  let r = await call('GET', '/rest/v1/customers?select=id&limit=1', { token: jwt(fake, 'wrong-secret') });
  ok(r.status === 401 || r.status === 403, 'token signed with a wrong secret is refused', String(r.status));
  r = await call('GET', '/rest/v1/customers?select=id&limit=1', { token: jwt(fake, '', 'none') });
  ok(r.status === 401 || r.status === 403, 'unsigned (alg none) token is refused', String(r.status));
  r = await call('GET', '/rest/v1/customers?select=id&limit=1', { token: 'not.a.token' });
  ok(r.status === 401 || r.status === 403, 'garbage token is refused', String(r.status));
  if (SECRET) {
    r = await call('GET', '/rest/v1/customers?select=id&limit=1', { token: jwt({ ...fake, role: 'authenticated', exp: now - 60 }, SECRET) });
    ok(r.status === 401, 'expired token is refused', String(r.status));
  }
  r = await call('GET', '/auth/v1/admin/users', { token: ANON });
  ok(r.status === 401 || r.status === 403, 'anon key cannot use the auth admin API', String(r.status));
}

// ---------------------------------------------------------------- 3. retail sign-up
console.log('\n=== 3. Retail sign-up and booking');
const retailEmail = `qa.retail.${rnd}@example.com`;
{
  const meta = { kind: 'retail', owner_name: 'QA Retail', city: 'Hyderabad', pincode: '500001', language: 'en' };
  let r = await call('POST', '/auth/v1/signup', { body: { email: `qa.bad.${rnd}@example.com`, password: 'Retail@786', data: { ...meta, phone: '9999999999' } } });
  ok(r.status >= 400, 'sign-up with a fake mobile (9999999999) is refused', String(r.status));
  r = await call('POST', '/auth/v1/signup', { body: { email: `qa.short.${rnd}@example.com`, password: '123', data: { ...meta, phone: phone() } } });
  ok(r.status >= 400, 'sign-up with a 3-letter password is refused', String(r.status));
  r = await call('POST', '/auth/v1/signup', { body: { email: retailEmail, password: PW, data: { ...meta, phone: phone() } } });
  ok(r.status === 200, 'retail sign-up accepted', `${r.status} ${r.text.slice(0, 120)}`);
  r = await call('POST', '/auth/v1/token?grant_type=password', { body: { email: retailEmail, password: PW } });
  ok(r.status >= 400, 'cannot sign in before the email code is entered', String(r.status));
  const code = await otpFor(retailEmail);
  ok(!!code, 'email code arrives');
  r = await call('POST', '/auth/v1/verify', { body: { type: 'signup', email: retailEmail, token: '000000' === code ? '111111' : '000000' } });
  ok(r.status >= 400, 'a wrong code is refused', String(r.status));
  r = await call('POST', '/auth/v1/verify', { body: { type: 'signup', email: retailEmail, token: code } });
  ok(r.status === 200 && r.json?.access_token, 'the right code signs the customer in', String(r.status));
}
const retail = await login(retailEmail);
ok(!!retail, 'retail signs in with password');
let productId, retailPrice, bookingId;
{
  const me = await rpc('my_profile', {}, retail);
  ok(me.json?.type === 'retail' && me.json?.status === 'active', 'retail account is active at once', JSON.stringify(me.json).slice(0, 100));
  ok(!('price_category_id' in (me.json ?? {})), 'profile does not reveal the price category');
  const s = await rpc('search_products', { q: '6468', lim: 5, off: 0 }, retail);
  const hit = (s.json ?? []).find((x) => x.code === '6468');
  ok(!!hit, 'search finds product #6468');
  productId = hit?.id;
  const real = await svc(`/rest/v1/products?id=eq.${productId}&select=retail_price`);
  retailPrice = Number(hit?.my_price ?? hit?.price);
  if (real) ok(retailPrice === Number(real[0].retail_price), `retail sees the retail price (${retailPrice})`);
  const c = await rpc('cart_set', { p_product: productId, p_qty: 3, p_note: 'QA' }, retail);
  ok(c.status === 200, 'add 3 to cart');
  const pb = await rpc('place_booking', { p_note: 'QA booking', p_coupon: null }, retail);
  bookingId = pb.json?.id;
  ok(pb.status === 200 && bookingId, 'booking placed', pb.text.slice(0, 120));
  const d = await rpc('booking_detail', { p_id: bookingId }, retail);
  const total = Number(d.json?.total_amount ?? d.json?.booking?.total_amount);
  ok(total === retailPrice * 3, `booking total is worked out by the server (${total} = 3 x ${retailPrice})`);
  // tampering
  let r = await call('PATCH', `/rest/v1/bookings?id=eq.${bookingId}`, { token: retail, body: { total_amount: 1 }, headers: { prefer: 'return=representation' } });
  const after = await svc(`/rest/v1/bookings?id=eq.${bookingId}&select=total_amount`);
  ok(!after || Number(after[0].total_amount) === total, 'customer cannot rewrite the booking total', `${r.status}`);
  r = await call('PATCH', '/rest/v1/customers?select=id', { token: retail, body: { type: 'wholesale', special_discount_pct: 90 }, headers: { prefer: 'return=representation' } });
  ok(r.status >= 400 || (Array.isArray(r.json) && r.json.length === 0), 'customer cannot make itself wholesale or give itself a discount', `${r.status}`);
  r = await rpc('admin_dashboard', { p_from: new Date(Date.now() - 864e5).toISOString(), p_to: new Date().toISOString() }, retail);
  ok(r.status >= 400, 'customer cannot call staff functions', String(r.status));
  r = await call('GET', '/rest/v1/product_prices?select=*&limit=5', { token: retail });
  ok(r.status >= 400 || (Array.isArray(r.json) && r.json.length === 0), 'customer cannot read the wholesale price list');
  r = await call('POST', '/rest/v1/admins', { token: retail, body: { name: 'x', email: retailEmail, role: 'owner' } });
  ok(r.status >= 400, 'customer cannot make itself an admin', String(r.status));
}

// ---------------------------------------------------------------- 4. wholesale sign-up + approval
console.log('\n=== 4. Wholesaler sign-up, approval, prices');
const wsEmail = `qa.dealer.${rnd}@example.com`;
let wsToken;
{
  const meta = { kind: 'wholesale', owner_name: 'QA Dealer', firm_name: 'QA Hardware', gstin: '', address: 'Begum Bazar', city: 'Hyderabad', pincode: '500012', language: 'en' };
  let r = await call('POST', '/auth/v1/signup', { body: { email: wsEmail, password: PW, data: { ...meta, phone: phone() } } });
  ok(r.status === 200, 'wholesale sign-up accepted', `${r.status} ${r.text.slice(0, 100)}`);
  const code = await otpFor(wsEmail);
  r = await call('POST', '/auth/v1/verify', { body: { type: 'signup', email: wsEmail, token: code } });
  wsToken = r.json?.access_token;
  ok(!!wsToken, 'dealer verifies the email code');
  const me = await rpc('my_profile', {}, wsToken);
  ok(/^pending/.test(me.json?.status ?? ''), 'dealer waits for approval', me.json?.status);
  const cat = await call('GET', '/rest/v1/v_catalogue?select=id&limit=5', { token: wsToken });
  ok(Array.isArray(cat.json) && cat.json.length === 0, 'waiting dealer sees no products or prices');
  r = await rpc('cart_set', { p_product: productId, p_qty: 1, p_note: null }, wsToken);
  ok(r.status >= 400, 'waiting dealer cannot use the cart', String(r.status));
}
const manager = await login('manager@madina.demo');
const dispatch = await login('dispatch@madina.demo');
ok(!!manager && !!dispatch, 'manager and dispatch staff sign in');
{
  const cust = await call('GET', `/rest/v1/customers?email=eq.${encodeURIComponent(wsEmail)}&select=id,status`, { token: manager });
  const cid = cust.json?.[0]?.id;
  ok(!!cid, 'manager sees the new dealer in requests');
  const pcs = await call('GET', '/rest/v1/price_categories?select=id,name&order=sort', { token: manager });
  const c1 = pcs.json?.[0];
  let r = await rpc('approve_customer', { p_id: cid, p_type: 'wholesale', p_price_category: c1?.id, p_discount: null, p_credit_limit: null, p_note: null }, dispatch);
  ok(r.status >= 400, 'dispatch cannot approve a dealer', String(r.status));
  r = await rpc('approve_customer', { p_id: cid, p_type: 'wholesale', p_price_category: c1?.id, p_discount: null, p_credit_limit: null, p_note: null }, manager);
  ok(r.status < 300, `manager approves the dealer into ${c1?.name}`, r.text.slice(0, 120));
  const p = await rpc('my_price', { p_product: productId }, wsToken);
  const list = await call('GET', `/rest/v1/product_prices?product_id=eq.${productId}&price_category_id=eq.${c1?.id}&select=price`, { token: manager });
  ok(Number(p.json) === Number(list.json?.[0]?.price) && Number(p.json) !== retailPrice, `dealer now sees the ${c1?.name} price (${p.json}, retail ${retailPrice})`);
  const other = await call('GET', '/rest/v1/v_my_bookings?select=id', { token: wsToken });
  ok(Array.isArray(other.json) && !other.json.some((b) => b.id === bookingId), "dealer cannot see the retail customer's booking");
  const bd = await rpc('booking_detail', { p_id: bookingId }, wsToken);
  ok(bd.status >= 400 || bd.json == null, "dealer cannot open the retail customer's booking", String(bd.status));
}

// ---------------------------------------------------------------- 5. staff roles over HTTP
console.log('\n=== 5. Staff');
{
  let r = await rpc('admin_set_booking_status', { p_id: bookingId, p_status: 'confirmed', p_remark: 'QA' }, dispatch);
  ok(r.status < 300, 'dispatch confirms the booking', r.text.slice(0, 120));
  const d = await rpc('booking_detail', { p_id: bookingId }, retail);
  ok((d.json?.status ?? d.json?.booking?.status) === 'confirmed', 'customer sees the booking as confirmed');
  r = await call('PATCH', `/rest/v1/bookings?id=eq.${bookingId}`, { token: dispatch, body: { total_amount: 1 }, headers: { prefer: 'return=representation' } });
  const after = await svc(`/rest/v1/bookings?id=eq.${bookingId}&select=total_amount`);
  ok(r.status >= 400 && (!after || Number(after[0].total_amount) !== 1), 'dispatch cannot rewrite a booking total through the API', String(r.status));
  r = await rpc('admin_save_prices', { p_product: productId, p_retail: 1, p_prices: {} }, dispatch);
  ok(r.status >= 400, 'dispatch cannot change prices', String(r.status));
  r = await call('PATCH', '/rest/v1/settings?key=eq.shop_name', { token: manager, body: { value: 'Hacked' }, headers: { prefer: 'return=representation' } });
  ok(r.status >= 400 || (Array.isArray(r.json) && r.json.length === 0), 'manager cannot change owner-only settings', String(r.status));
  r = await call('PATCH', '/rest/v1/admins?email=eq.manager@madina.demo', { token: manager, body: { role: 'owner' } });
  ok(r.status >= 400, 'manager cannot promote itself to owner', String(r.status));
}

// ---------------------------------------------------------------- 6. admin panel (web)
console.log('\n=== 6. Admin panel');
{
  for (const p of ['/', '/orders', '/customers', '/settings', '/products']) {
    const r = await fetch(PANEL + p, { redirect: 'manual' });
    ok(r.status >= 300 && r.status < 400 && (r.headers.get('location') ?? '').includes('/login'), `panel ${p} sends a visitor to the login page`, String(r.status));
  }
  const r = await fetch(PANEL + '/orders', { redirect: 'manual', headers: { 'x-middleware-subrequest': 'middleware:middleware:middleware:middleware:middleware' } });
  ok(r.status >= 300 && r.status < 400, 'middleware bypass header does not open the panel', String(r.status));
  const h = await fetch(PANEL + '/login');
  ok(h.headers.get('x-frame-options') === 'DENY' && h.headers.get('x-content-type-options') === 'nosniff', 'panel sends anti-framing and no-sniff headers');
  ok(!h.headers.get('x-powered-by'), 'panel does not announce its framework');
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
