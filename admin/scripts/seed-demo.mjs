// Demo data that needs the service key: logins and pictures.
// The catalogue itself comes from supabase/seed.sql (run by `supabase db reset`).
//
//   cd admin && npm run seed:demo
//
// Reads NEXT_PUBLIC_SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY from the environment or admin/.env.local.
// Set DEMO_PASSWORD to choose the password; otherwise one is made up and printed once.
// Safe to run again: existing users and files are kept.
import { createClient } from '@supabase/supabase-js';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { randomBytes } from 'node:crypto';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const envFile = join(here, '..', '.env.local');
if (existsSync(envFile)) {
  for (const line of readFileSync(envFile, 'utf8').split('\n')) {
    const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
    if (m && !process.env[m[1]]) process.env[m[1]] = m[2].replace(/^["']|["']$/g, '');
  }
}
const url = process.env.SUPABASE_URL || process.env.NEXT_PUBLIC_SUPABASE_URL;
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key) {
  console.error('Set NEXT_PUBLIC_SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY (admin/.env.local).');
  process.exit(1);
}
const db = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
const password = process.env.DEMO_PASSWORD || randomBytes(9).toString('base64url');
const fail = (what, error) => { console.error(`✗ ${what}: ${error.message ?? error}`); process.exit(1); };

// ------------------------------------------------------------ pictures → media/seed/
const mediaDir = join(here, '..', '..', 'supabase', 'seed-media');
const files = readdirSync(mediaDir).filter((f) => f.endsWith('.png'));
for (const f of files) {
  const { error } = await db.storage.from('media').upload(`seed/${f}`, readFileSync(join(mediaDir, f)), { contentType: 'image/png', upsert: true });
  if (error) fail(`upload ${f}`, error);
}
console.log(`✓ ${files.length} pictures in media/seed/`);

// ------------------------------------------------------------ users
async function findUser(email) {
  for (let page = 1; page < 50; page++) {
    const { data, error } = await db.auth.admin.listUsers({ page, perPage: 200 });
    if (error) fail('list users', error);
    const u = data.users.find((x) => x.email === email);
    if (u || data.users.length < 200) return u ?? null;
  }
  return null;
}
async function ensureUser(email, meta) {
  const old = await findUser(email);
  if (old) return { user: old, created: false };
  const { data, error } = await db.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: meta });
  if (error) fail(`create ${email}`, error);
  return { user: data.user, created: true };
}

const made = [];
for (const a of [
  { email: 'owner@madina.demo', name: 'Demo Owner', role: 'owner' },
  { email: 'manager@madina.demo', name: 'Demo Manager', role: 'manager' },
  { email: 'dispatch@madina.demo', name: 'Demo Dispatch', role: 'dispatch' },
]) {
  const { user, created } = await ensureUser(a.email, { is_admin: true, name: a.name });
  if (created) {
    const { error } = await db.from('admins').insert({ auth_user_id: user.id, name: a.name, email: a.email, role: a.role });
    if (error) fail(`admin ${a.email}`, error);
    made.push(`${a.role.padEnd(10)} ${a.email}`);
  }
}

const { data: cat1, error: pcErr } = await db.from('price_categories').select('id').eq('is_default', true).maybeSingle();
if (pcErr || !cat1) fail('default price category', pcErr ?? new Error('none — run the migrations first'));

const customers = [
  { email: 'retail@madina.demo', meta: { kind: 'retail', owner_name: 'Ravi Kumar', phone: '9849012345', city: 'Hyderabad', pincode: '500003', language: 'en' } },
  { email: 'wholesale@madina.demo', meta: { kind: 'wholesale', owner_name: 'Mohammed Saleem', firm_name: 'Sri Sai Hardware', phone: '9705123456', city: 'Hyderabad', pincode: '500003', address: 'Ranigunj, Secunderabad', language: 'hi' },
    approve: true },
  { email: 'newdealer@madina.demo', meta: { kind: 'wholesale', owner_name: 'Suresh Reddy', firm_name: 'Reddy Tools', phone: '8341234567', city: 'Warangal', pincode: '506002', language: 'te' } },
];
for (const c of customers) {
  const { user, created } = await ensureUser(c.email, c.meta);
  if (!created) continue;
  if (c.approve) {
    const { data: cu } = await db.from('customer_users').select('customer_id').eq('auth_user_id', user.id).single();
    const { error } = await db.from('customers').update({ status: 'active', price_category_id: cat1.id, approved_at: new Date().toISOString() }).eq('id', cu.customer_id);
    if (error) fail(`approve ${c.email}`, error);
  }
  made.push(`${(c.approve ? 'wholesale' : c.meta.kind === 'retail' ? 'retail' : 'waiting').padEnd(10)} ${c.email}`);
}

if (made.length) {
  console.log('✓ New demo logins (all use the same password):');
  for (const m of made) console.log('   ' + m);
  if (!process.env.DEMO_PASSWORD) console.log(`   password: ${password}   ← shown only now`);
} else {
  console.log('✓ Demo logins already exist; nothing changed.');
}
