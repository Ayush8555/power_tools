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
// service-role write, only to set up what the admin panel / edge functions would do (never used as a customer)
const svcCall = async (method, path, body, headers = {}) => {
  const r = await fetch(API + path, { method, headers: { apikey: SERVICE, authorization: 'Bearer ' + SERVICE, 'content-type': 'application/json', ...headers }, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await r.text(); let json = null; try { json = JSON.parse(text); } catch { /* not json */ }
  return { status: r.status, json, text };
};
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
  // what the app does at once: confirming made the earlier password unusable (D1), the verified session sets it
  const setPw = await call('PUT', '/auth/v1/user', { token: r.json?.access_token, body: { password: PW } });
  ok(setPw.status === 200, 'the verified session sets the password', String(setPw.status));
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
  await call('PUT', '/auth/v1/user', { token: wsToken, body: { password: PW } });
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
  const csp = h.headers.get('content-security-policy') ?? '';
  ok(/default-src 'self'/.test(csp) && /frame-ancestors 'none'/.test(csp) && /object-src/.test(csp) && /base-uri 'self'/.test(csp) && !/script-src[^;]*https?:/.test(csp),
    'panel sends a Content-Security-Policy without third-party script hosts (A19)', csp.slice(0, 160));
  ok(/max-age=\d{8,}/.test(h.headers.get('strict-transport-security') ?? ''), 'panel sends Strict-Transport-Security (A19)');
  const dl = await fetch(PANEL + '/delete-account');
  ok(dl.status === 200 && !!dl.headers.get('content-security-policy'), 'public delete-account page loads with the same headers');
}

// ---------------------------------------------------------------- 7. attack round 1 regressions (0018)
console.log('\n=== 7. Attack round 1 regressions');
const fromLink = async (url) => {
  const r = await fetch(url, { redirect: 'manual' });
  const loc = r.headers.get('location') ?? '';
  return new URLSearchParams(loc.split('#')[1] ?? '').get('access_token');
};
async function mailFor(email) {
  for (let i = 0; i < 30; i++) {
    const l = await (await fetch(`${MAIL}/api/v1/search?query=${encodeURIComponent('to:' + email)}`)).json();
    if (l.messages?.length) return (await fetch(`${MAIL}/api/v1/message/${l.messages[0].ID}`)).json();
    await sleep(1000);
  }
  return null;
}
const dealer = SERVICE ? (await svc(`/rest/v1/customers?email=eq.${encodeURIComponent(wsEmail)}&select=id`))?.[0]?.id : null;
{
  // A1: sign-up metadata can no longer attach a stranger to a dealer as staff
  const em = `qa.staffof.${rnd}@example.com`;
  let r = await call('POST', '/auth/v1/signup', { body: { email: em, password: PW, data: { kind: 'retail', owner_name: 'QA Intruder', city: 'Hyderabad', pincode: '500001', language: 'en', phone: phone(), staff_of: dealer } } });
  ok(r.status === 200, 'sign-up with staff_of in the metadata is just a normal sign-up', String(r.status));
  // A5: nothing is created for an unverified email
  if (SERVICE) {
    const before = await svc(`/rest/v1/customers?email=eq.${encodeURIComponent(em)}&select=id`);
    ok(Array.isArray(before) && before.length === 0, 'no customer row exists before the email code is entered (A5)');
  }
  const code = await otpFor(em);
  r = await call('POST', '/auth/v1/verify', { body: { type: 'signup', email: em, token: code } });
  const tok = r.json?.access_token;
  const me = await rpc('my_profile', {}, tok);
  ok(!!tok && me.json?.customer_id && me.json.customer_id !== dealer, 'staff_of in sign-up data is ignored: the person gets their own account (A1)', JSON.stringify(me.json ?? {}).slice(0, 80));
  if (SERVICE) {
    const after = await svc(`/rest/v1/customers?email=eq.${encodeURIComponent(em)}&select=id,status`);
    ok(after?.length === 1, 'the customer row is created once the email is verified (A5)');
  }
}
let staffTok = null;
if (SERVICE && dealer) {
  // A1: staff join only through an owner's invite (what the invite-staff function does), never through sign-up data
  const bad = `qa.badinvite.${rnd}@example.com`;
  let r = await svcCall('POST', '/auth/v1/invite', { email: bad, data: { staff_invite: crypto.randomBytes(32).toString('hex') } });
  ok(r.status >= 400, 'an invite with a made-up staff token is refused (A1)', String(r.status));
  const em = `qa.staff.${rnd}@example.com`;
  const token = crypto.randomBytes(32).toString('hex');
  const owner = (await svc(`/rest/v1/customer_users?customer_id=eq.${dealer}&role=eq.owner&select=id`))?.[0]?.id;
  r = await svcCall('POST', '/rest/v1/staff_invites', { token, customer_id: dealer, email: em, name: 'QA Staff', phone: phone(), invited_by: owner }, { prefer: 'return=minimal' });
  ok(r.status < 300, 'owner invite is stored', r.text.slice(0, 120));
  r = await svcCall('POST', '/auth/v1/invite', { email: em, data: { staff_invite: token, name: 'QA Staff' } });
  ok(r.status === 200, 'invite email is sent', r.text.slice(0, 120));
  const m = await mailFor(em);
  const link = (m?.Text ?? '').match(/https?:\/\/\S+verify\S+/)?.[0]?.replace(/&amp;/g, '&');
  staffTok = link ? await fromLink(link) : null;
  let pre = await rpc('my_profile', {}, staffTok);
  ok(!pre.json?.customer_id, 'opening the invite link links nobody yet (D2)', JSON.stringify(pre.json ?? {}).slice(0, 80));
  const info = await rpc('staff_invite_info', {}, staffTok);
  ok(!!info.json?.firm, 'the invite page can show the inviting firm (D2)', info.text.slice(0, 80));
  await call('PUT', '/auth/v1/user', { token: staffTok, body: { password: PW } });
  r = await rpc('accept_staff_invite', {}, staffTok);
  ok(r.status === 200, 'the invited person accepts (D2)', r.text.slice(0, 80));
  const me = await rpc('my_profile', {}, staffTok);
  ok(me.json?.customer_id === dealer && me.json?.role === 'staff', 'the invited person joins the dealer as staff', JSON.stringify(me.json ?? {}).slice(0, 100));
  r = await svcCall('POST', '/auth/v1/invite', { email: `qa.reuse.${rnd}@example.com`, data: { staff_invite: token } });
  ok(r.status >= 400, 'an invite token works once, for its own email only (A1)', String(r.status));
}
{
  // A2: two customers race for a coupon with one use left: only one gets it
  if (SERVICE) {
    const cc = `QA${rnd}`.toUpperCase();
    const old = (await svc('/rest/v1/settings?key=eq.coupons_enabled&select=value'))?.[0]?.value;
    await svcCall('POST', '/rest/v1/settings', { key: 'coupons_enabled', value: true }, { prefer: 'resolution=merge-duplicates' });
    let r = await svcCall('POST', '/rest/v1/coupons', { code: cc, kind: 'flat', value: 1, usage_limit: 1, per_customer_limit: 1 }, { prefer: 'return=minimal' });
    ok(r.status < 300, 'test coupon with one use is created', r.text.slice(0, 100));
    await rpc('cart_set', { p_product: productId, p_qty: 2, p_note: null }, retail);
    await rpc('cart_set', { p_product: productId, p_qty: 2, p_note: null }, wsToken);
    const res = await Promise.all([rpc('place_booking', { p_note: null, p_coupon: cc }, retail), rpc('place_booking', { p_note: null, p_coupon: cc }, wsToken)]);
    const used = await svc(`/rest/v1/bookings?coupon_code=eq.${cc}&select=id`);
    ok(used?.length === 1, 'a one-use coupon is used once even when two bookings race (A2)', `${used?.length} uses; ${res.map((x) => x.status).join(',')}`);
    await svcCall('PATCH', `/rest/v1/coupons?code=eq.${cc}`, { is_active: false });
    await svcCall('POST', '/rest/v1/settings', { key: 'coupons_enabled', value: old ?? false }, { prefer: 'resolution=merge-duplicates' });
    for (const x of res) if (x.status === 200 && x.json?.id) await rpc('cancel_my_booking', { p_id: x.json.id, p_reason: 'QA' }, x === res[0] ? retail : wsToken);
  }
  // A8: replies and notifications must point at something real
  let r = await rpc('reply_ticket', { p_id: crypto.randomUUID(), p_message: 'hi', p_close: false }, manager);
  ok(r.status >= 400, 'a reply to a ticket that does not exist is refused (A8)', String(r.status));
  // A10: dispatch sees orders and challans, not the business numbers or price lists
  r = await rpc('admin_dashboard', { p_from: new Date(Date.now() - 864e5).toISOString(), p_to: new Date().toISOString() }, dispatch);
  ok(r.status >= 400, 'dispatch cannot open the dashboard (A10)', String(r.status));
  r = await call('GET', '/rest/v1/product_prices?select=price&limit=5', { token: dispatch });
  ok(Array.isArray(r.json) && r.json.length === 0, 'dispatch cannot read the dealer price lists (A10)');
  const sd = await call('GET', '/rest/v1/settings?select=key', { token: dispatch });
  const sm = await call('GET', '/rest/v1/settings?select=key', { token: manager });
  ok(Array.isArray(sd.json) && Array.isArray(sm.json) && sd.json.length < sm.json.length, 'dispatch reads only the shop details from settings (A10)', `${sd.json?.length} vs ${sm.json?.length}`);
  // A11: what customers write has length and rate limits
  r = await rpc('create_ticket', { p_subject: 'QA', p_message: 'x'.repeat(5000) }, retail);
  ok(r.status >= 400, 'a 5000-letter help message is refused (A11)', String(r.status));
  r = await rpc('cart_set', { p_product: productId, p_qty: 5000000, p_note: null }, retail);
  ok(r.status >= 400, 'a quantity of 5 million is refused (A11)', String(r.status));
  // A20: same password rule as the app
  r = await call('POST', '/auth/v1/signup', { body: { email: `qa.weak.${rnd}@example.com`, password: 'abcdefgh', data: { kind: 'retail', owner_name: 'QA', city: 'X', pincode: '500001', language: 'en', phone: phone() } } });
  ok(r.status >= 400, 'a password without a number is refused (A20)', String(r.status));
}
{
  // A3/A4/A6: a deletion request from the website without sign-in cannot delete anything until staff verify it
  let r = await rpc('web_deletion_request', { p_email: retailEmail });
  ok(r.status < 300, 'web deletion request is accepted', String(r.status));
  r = await rpc('web_deletion_request', { p_email: retailEmail });
  ok(r.status < 300, 'asking again gives the same answer', String(r.status));
  const reqs = SERVICE ? await svc(`/rest/v1/deletion_requests?email=eq.${encodeURIComponent(retailEmail)}&select=id,verified`) : null;
  if (reqs) {
    ok(reqs.length === 1 && reqs[0].verified === false, 'it is stored once, marked not verified (A3)');
    r = await rpc('complete_deletion', { p_req: reqs[0].id }, manager);
    ok(r.status >= 400 && /unverified_request/.test(r.text), 'an unverified request cannot be completed (A3)', r.text.slice(0, 100));
    const me = await rpc('my_profile', {}, retail);
    ok(!me.json?.pending_deletion, 'an unverified request does not mark the account (A4)');
    r = await rpc('verify_deletion_request', { p_req: reqs[0].id }, dispatch);
    ok(r.status >= 400, 'dispatch cannot verify a deletion request', String(r.status));
    r = await rpc('verify_deletion_request', { p_req: reqs[0].id }, manager);
    ok(r.status < 300, 'manager marks it verified after calling the customer', r.text.slice(0, 100));
  }
  if (staffTok && SERVICE) {
    // A6: a staff member deleting their login does not delete the dealer's firm
    r = await rpc('request_account_deletion', { p_source: 'app' }, staffTok);
    ok(r.status < 300, 'staff asks to delete their own login', r.text.slice(0, 100));
    const sr = (await svc(`/rest/v1/deletion_requests?customer_id=eq.${dealer}&processed_at=is.null&select=id,customer_user_id,verified`)) ?? [];
    ok(sr.length === 1 && !!sr[0].customer_user_id && sr[0].verified, 'the request is for that staff login only (A6)');
    r = await rpc('complete_deletion', { p_req: sr[0]?.id }, manager);
    ok(r.status < 300, 'manager completes the staff request', r.text.slice(0, 100));
    const d = await rpc('my_profile', {}, wsToken);
    ok(d.json?.status === 'active' && !d.json?.pending_deletion, "the dealer's account stays active (A6)", JSON.stringify(d.json ?? {}).slice(0, 80));
  }
}

// ---------------------------------------------------------------- 8. attack round 2 regressions (0020)
console.log('\n=== 8. Attack round 2 regressions');
{
  const ownerLogin = SERVICE ? (await svc(`/rest/v1/admins?email=eq.owner%40madina.demo&select=auth_user_id`))?.[0]?.auth_user_id : null;
  const retailCust = SERVICE ? (await svc(`/rest/v1/customers?email=eq.${encodeURIComponent(retailEmail)}&select=id`))?.[0]?.id : null;
  if (ownerLogin && retailCust) {
    let r = await call('POST', '/rest/v1/customer_users', { token: manager, body: { customer_id: retailCust, auth_user_id: ownerLogin, name: 'x', role: 'staff', is_active: true } });
    ok(r.status >= 400, "B1 a manager cannot link the owner's login to a customer", `${r.status} ${r.text.slice(0, 80)}`);
    const cu = (await svc(`/rest/v1/customer_users?customer_id=eq.${retailCust}&select=id`))?.[0]?.id;
    r = await call('PATCH', `/rest/v1/customer_users?id=eq.${cu}`, { token: manager, body: { auth_user_id: ownerLogin } });
    ok(r.status >= 400, "B1 a manager cannot repoint a customer login at the owner's login", `${r.status} ${r.text.slice(0, 80)}`);
    const linked = await svc(`/rest/v1/customer_users?auth_user_id=eq.${ownerLogin}&select=id`);
    ok(Array.isArray(linked) && linked.length === 0, 'B1 the owner login is linked to no customer');
    r = await rpc('deletion_logins', { p_req: '00000000-0000-0000-0000-000000000000' }, manager);
    ok(r.status >= 400, 'B1 only the server lists the logins a deletion removes', String(r.status));
  }
  let r = await call('POST', '/rest/v1/admin_alerts', { token: dispatch, body: { kind: 'new_booking', title: 'Pay here', link: '//evil.test' } });
  ok(r.status >= 400, 'B4 dispatch cannot write an alert', String(r.status));
  const before = SERVICE ? (await svc('/rest/v1/admin_alerts?select=id'))?.length : null;
  r = await call('DELETE', '/rest/v1/admin_alerts?id=not.is.null', { token: dispatch });
  const after = SERVICE ? (await svc('/rest/v1/admin_alerts?select=id'))?.length : null;
  ok(r.status >= 400 || before === after, 'B4 dispatch cannot delete alerts', `${r.status} ${before} -> ${after}`);
  r = await call('POST', '/rest/v1/device_tokens', { token: retail, body: { fcm_token: 'qa-direct-' + rnd, platform: 'android' } });
  ok(r.status >= 400, 'B5 a device token cannot be written directly', String(r.status));
  if (retailCust) {
    r = await rpc('generate_challan', { p_customer: retailCust, p_booking_ids: [bookingId], p_items: [], p_date: null, p_transport: null, p_vehicle: null, p_lr: null, p_notes: null, p_visible: false }, manager);
    ok(r.status === 200, 'B3 a challan from the booking is made', r.text.slice(0, 100));
    r = await rpc('generate_challan', { p_customer: retailCust, p_booking_ids: [bookingId], p_items: [], p_date: null, p_transport: null, p_vehicle: null, p_lr: null, p_notes: null, p_visible: false }, manager);
    ok(r.status >= 400 && /already_challaned/.test(r.text), 'B3 the same booking cannot be put on a second challan', r.text.slice(0, 100));
    r = await rpc('generate_challan', { p_customer: retailCust, p_booking_ids: [bookingId], p_items: [{ code: '6468', name: 'x', qty: 1, rate: retailPrice }], p_date: null, p_transport: null, p_vehicle: null, p_lr: null, p_notes: null, p_visible: false }, dispatch);
    ok(r.status >= 400, 'B3 dispatch cannot print the same goods again', r.text.slice(0, 100));
  }
  if (SERVICE) {
    const b = await fetch(API + '/storage/v1/bucket/customer', { headers: { apikey: SERVICE, authorization: 'Bearer ' + SERVICE } });
    if (b.status === 200) { const j = await b.json(); ok(j.public === false, 'B6 the customer photo bucket is private'); }
  }
}

// ---------------------------------------------------------------- 9. attack round 3 regressions (0021)
console.log('\n=== 9. Attack round 3 regressions');
{
  // C1: someone signs up first with the victim's email; the victim signs up later and enters the code
  const vEmail = `qa.victim.${rnd}@example.com`;
  const t0 = Date.now();
  let r = await call('POST', '/auth/v1/signup', { body: { email: vEmail, password: 'Attacker123', data: { kind: 'wholesale', owner_name: 'ATTACKER SET', firm_name: 'EVIL', phone: phone() } } });
  ok(r.status === 200, 'C1 setup: an attacker pre-registers the victim email', `${r.status} ${r.text.slice(0, 80)}`);

  // C4: coupon codes cannot be tested through read-only GET calls
  r = await call('GET', `/rest/v1/rpc/cart_summary?p_coupon=WRONG${rnd}`, { token: retail });
  ok(r.status === 200 && r.json?.coupon_error === 'use_post', 'C4 a GET cart check does not test coupon codes', r.text.slice(0, 100));
  r = await call('GET', `/rest/v1/rpc/place_booking?p_coupon=WRONG${rnd}`, { token: retail });
  ok(r.status >= 400, 'C4 booking refuses a GET call', `${r.status} ${r.text.slice(0, 80)}`);

  // C7: dispatch cannot clear everyone's unread alerts
  r = await call('PATCH', '/rest/v1/admin_alerts?read_at=is.null', { token: dispatch, body: { read_at: new Date().toISOString() } });
  ok(r.status >= 400, 'C7 dispatch cannot mark alerts read for everyone', String(r.status));
  r = await rpc('mark_alerts_read', { p_id: null }, dispatch);
  ok(r.status < 300, 'C7 dispatch marks alerts read for itself', r.text.slice(0, 80));
  const mine = await call('GET', '/rest/v1/admin_alert_reads?select=alert_id', { token: manager });
  ok(Array.isArray(mine.json) && mine.json.length === 0, "C7 the manager's alerts are still unread", mine.text.slice(0, 80));

  // C2: parallel challans for the same bookings are made one after the other
  const retailCust = SERVICE ? (await svc(`/rest/v1/customers?email=eq.${encodeURIComponent(retailEmail)}&select=id`))?.[0]?.id : null;
  const ids = [];
  for (let i = 0; i < 2; i++) {
    await rpc('cart_set', { p_product: productId, p_qty: 4, p_note: null }, retail);
    const b = await rpc('place_booking', { p_note: 'C2', p_coupon: null }, retail);
    if (b.json?.id) ids.push(b.json.id);
  }
  if (retailCust && ids.length === 2) {
    for (const id of ids) await rpc('admin_set_booking_status', { p_id: id, p_status: 'confirmed', p_remark: 'C2' }, manager);
    const rate = Number((await svc(`/rest/v1/booking_items?booking_id=eq.${ids[0]}&select=unit_price`))?.[0]?.unit_price);
    const mk = (bids, qty) => rpc('generate_challan', { p_customer: retailCust, p_booking_ids: bids, p_items: [{ code: '6468', name: 'x', qty, rate }],
      p_date: null, p_transport: null, p_vehicle: null, p_lr: null, p_notes: null, p_visible: false }, dispatch);
    r = await mk(ids, 1);
    ok(r.status === 200, 'C2 setup: a joint challan for both bookings', r.text.slice(0, 100));
    const res = await Promise.all([mk(ids, 7), mk(ids, 7), mk([ids[0]], 3), mk([ids[1]], 3), mk(ids, 7)]);
    const ch = (await svc(`/rest/v1/challans?is_cancelled=eq.false&booking_ids=ov.{${ids.join(',')}}&select=total_qty`)) ?? [];
    const total = ch.reduce((a, c) => a + Number(c.total_qty), 0);
    ok(total <= 8, `C2 racing challans never send more than was booked (${total} of 8, ${res.filter((x) => x.status === 200).length} of 5 accepted)`);
  } else ok(false, 'C2 setup: two bookings', JSON.stringify(ids));

  // C1 continued: GoTrue only resends a code after 60 s
  await sleep(Math.max(0, 62000 - (Date.now() - t0)));
  const vPhone = phone();
  const typed = { kind: 'retail', owner_name: 'Real Victim', city: 'Hyderabad', phone: vPhone, language: 'en' };
  await rpc('release_stale_signup', { p_email: vEmail });
  r = await call('POST', '/auth/v1/signup', { body: { email: vEmail, password: 'Victim12345', data: typed } });
  ok(r.status === 200, 'C1 the victim signs up later', `${r.status} ${r.text.slice(0, 100)}`);
  const code = await otpFor(vEmail);
  r = await call('POST', '/auth/v1/verify', { body: { type: 'signup', email: vEmail, token: code } });
  const vt = r.json?.access_token;
  ok(!!vt, 'C1 the victim enters the code', r.text.slice(0, 80));
  // what the app does right after the code
  r = await call('PUT', '/auth/v1/user', { token: vt, body: { password: 'Victim12345' } });
  ok(r.status === 200, 'C1 the typed password is set again', `${r.status} ${r.text.slice(0, 80)}`);
  await call('POST', '/auth/v1/logout?scope=others', { token: vt });
  r = await rpc('refresh_my_signup', { p_data: typed }, vt);
  ok(r.status === 200 && r.json?.changed === true, 'C1 the account is rebuilt from what the victim typed', r.text.slice(0, 100));
  r = await call('POST', '/auth/v1/token?grant_type=password', { body: { email: vEmail, password: 'Attacker123' } });
  ok(r.status >= 400, "C1 the attacker's password no longer works", String(r.status));
  r = await call('POST', '/auth/v1/token?grant_type=password', { body: { email: vEmail, password: 'Victim12345' } });
  ok(r.status === 200, "C1 the victim's own password works", String(r.status));
  const me = await rpc('my_profile', {}, vt);
  ok(me.json?.owner_name === 'Real Victim' && me.json?.type === 'retail' && me.json?.status === 'active' && me.json?.phone === vPhone && !me.json?.firm_name,
    'C1 the victim gets the account they typed', JSON.stringify(me.json ?? {}).slice(0, 120));
}

// ---------------------------------------------------------------- 10. attack round 4 regressions (0022)
console.log('\n=== 10. Attack round 4 regressions');
{
  // D1: the attacker's c1race: an earlier sign-up's password must never log in once the victim enters the code
  const V = `qa.d1.${rnd}@example.com`;
  const t0 = Date.now();
  // is_admin in the attacker's own sign-up data must not exempt the account (0023)
  let r = await call('POST', '/auth/v1/signup', { body: { email: V, password: 'Attacker123', data: { kind: 'retail', owner_name: 'ATTACKER SET', phone: phone(), is_admin: 'true' } } });
  ok(r.status === 200, 'D1 setup: an attacker pre-registers the victim email', String(r.status));

  // D2: an invited (not accepted) email signed up normally becomes the person's own account
  const owner = (await svc(`/rest/v1/customer_users?customer_id=eq.${dealer}&role=eq.owner&select=id`))?.[0]?.id;
  const sq = `qa.d2.${rnd}@example.com`;
  const tokD2 = crypto.randomBytes(32).toString('hex');
  if (SERVICE && dealer) {
    await svcCall('POST', '/rest/v1/staff_invites', { token: tokD2, customer_id: dealer, email: sq, name: 'Squat', phone: null, invited_by: owner }, { prefer: 'return=minimal' });
    r = await svcCall('POST', '/auth/v1/invite', { email: sq, data: { staff_invite: tokD2, name: 'Squat' } });
    ok(r.status === 200, 'D2 setup: a dealer invites a stranger', r.text.slice(0, 80));
  }

  await sleep(Math.max(0, 62000 - (Date.now() - t0)));
  r = await call('POST', '/auth/v1/signup', { body: { email: V, password: 'Victim12345', data: { kind: 'retail', owner_name: 'Real Victim', phone: phone() } } });
  ok(r.status === 200, 'D1 the victim signs up', String(r.status));
  await sleep(1500);
  const code = await otpFor(V);
  let stop = false, got = null;
  const poll = async () => { while (!stop && !got) { const x = await call('POST', '/auth/v1/token?grant_type=password', { body: { email: V, password: 'Attacker123' } }); if (x.status === 200) got = x.json?.access_token; } };
  const loops = [poll(), poll(), poll(), poll()];
  await sleep(300);
  r = await call('POST', '/auth/v1/verify', { body: { type: 'signup', email: V, token: code } });
  const vt = r.json?.access_token;
  await sleep(400);   // a slow phone
  const up = await call('PUT', '/auth/v1/user', { token: vt, body: { password: 'Victim12345' } });
  const so = await call('POST', '/auth/v1/logout?scope=others', { token: vt });
  await sleep(300); stop = true; await Promise.all(loops);
  ok(!got, 'D1 the attacker never gets a token with the earlier password, even while racing the victim');
  ok(up.status === 200 && so.status === 204, 'D1 the victim sets the password and signs out other sessions', `${up.status} ${so.status}`);
  r = await call('POST', '/auth/v1/token?grant_type=password', { body: { email: V, password: 'Attacker123' } });
  ok(r.status >= 400, "D1 the earlier password stays unusable", String(r.status));
  r = await call('POST', '/auth/v1/token?grant_type=password', { body: { email: V, password: 'Victim12345' } });
  ok(r.status === 200, "D1 the victim's password works", String(r.status));

  if (SERVICE && dealer) {
    const typed = { kind: 'retail', owner_name: 'Own Person', phone: phone() };
    r = await call('POST', '/auth/v1/signup', { body: { email: sq, password: 'Own12345', data: typed } });
    const c2 = await otpFor(sq);
    r = await call('POST', '/auth/v1/verify', { body: { type: 'signup', email: sq, token: c2 } });
    const t2 = r.json?.access_token;
    if (t2) {
      await call('PUT', '/auth/v1/user', { token: t2, body: { password: 'Own12345' } });
      await rpc('refresh_my_signup', { p_data: typed }, t2);
      const me = await rpc('my_profile', {}, t2);
      ok(me.json?.role === 'owner' && me.json?.customer_id !== dealer, "D2 a normal sign-up on an invited email does not join the dealer's firm", JSON.stringify(me.json ?? {}).slice(0, 100));
      r = await rpc('accept_staff_invite', {}, t2);
      ok(r.status >= 400, 'D2 the dropped invite cannot be accepted afterwards', r.text.slice(0, 80));
    } else ok(false, 'D2 the invited email can sign up normally', r.text.slice(0, 100));
  }
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
