import { createHash, timingSafeEqual } from 'node:crypto';
import { NextResponse, type NextRequest } from 'next/server';
import { serviceClient } from '@/lib/supabase/server';

// TEMPORARY: one-time adding of the Super Steel catalogue products that are not in the app yet, removed right after.
// They are added HIDDEN with a ₹1 placeholder price and no wholesale rates (the owner sets the real price, then turns
// each on), with the
// hidden "Accessories" category of migration 0035 (same ids, so 0035 later finds them and adds nothing),
// and their catalogue photos. Only a caller holding the one-time token may use it: below is its SHA-256.
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';
export const maxDuration = 60;

const TOKEN_SHA256 = '98c9d59472bb37de97e6e0b64fe4df57e6054ea94916f8e7035cbf77c956bbfc';

function allowed(req: NextRequest) {
  const t = req.headers.get('x-import-token') ?? '';
  if (t.length < 32) return false;
  return timingSafeEqual(createHash('sha256').update(t).digest(), Buffer.from(TOKEN_SHA256, 'hex'));
}

const slug = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 40) || 'img';
const msg = (e: unknown) => (e instanceof Error ? e.message : String((e as { message?: string })?.message ?? e));
/** Same product id as the catalogue migration 0015 gives: md5('madina-product:' || lower(code))::uuid */
const pid = (code: string) => {
  const h = createHash('md5').update(`madina-product:${code.toLowerCase()}`).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
};

type Sub = { id: string; name_en: string; name_hi: string; name_te: string; image_url: string; sort: number };
type Cat = { id: string; name_en: string; name_hi: string; name_te: string; name_hil: string; icon_url: string; sort: number };
type NewProduct = { code: string; name: string; category: string; sub: string; kind: string; brand: string | null; pcs: number | null };

async function accessories(cat: Cat, subs: Sub[]) {
  const db = serviceClient();
  const found = await db.from('categories').select('id, name_en').ilike('name_en', 'accessories').order('created_at').limit(1);
  if (found.error) throw found.error;
  let catId = found.data[0]?.id as string | undefined;
  let catAdded = false;
  if (!catId) {
    const ins = await db.from('categories').insert({ ...cat, is_active: false });
    if (ins.error) throw ins.error;
    catId = cat.id; catAdded = true;
  }
  const have = await db.from('subcategories').select('id, name_en, category_id, parent_id');
  if (have.error) throw have.error;
  const add = subs.filter((s) => !have.data.some((h) => h.id === s.id || (h.category_id === catId && !h.parent_id && h.name_en.toLowerCase() === s.name_en.toLowerCase())))
    .map((s) => ({ ...s, category_id: catId, parent_id: null, name_hil: s.name_en }));
  if (add.length) {
    const ins = await db.from('subcategories').insert(add);
    if (ins.error) throw ins.error;
  }
  return { category: catId, catAdded, subsAdded: add.length };
}

async function products(rows: NewProduct[]) {
  const db = serviceClient();
  const [c, s, p] = await Promise.all([
    db.from('categories').select('id, name_en'),
    db.from('subcategories').select('id, name_en, category_id, parent_id'),
    db.from('products').select('code'),
  ]);
  for (const r of [c, s, p]) if (r.error) throw r.error;
  const codes = new Set(p.data!.map((x) => x.code.toLowerCase()));
  const skipped: { code: string; why: string }[] = [];
  const add = [];
  for (const r of rows) {
    if (codes.has(r.code.toLowerCase())) { skipped.push({ code: r.code, why: 'exists' }); continue; }
    const cat = c.data!.find((k) => k.name_en.toLowerCase() === r.category.toLowerCase());
    const sub = s.data!.find((k) => !k.parent_id && k.category_id === cat?.id && k.name_en.toLowerCase() === r.sub.toLowerCase());
    if (!sub || !['machine', 'spare', 'accessory'].includes(r.kind)) { skipped.push({ code: r.code, why: `no sub-category ${r.category} / ${r.sub}` }); continue; }
    add.push({ id: pid(r.code), code: r.code, name_en: r.name, name_hil: r.name, subcategory_id: sub.id, kind: r.kind, brand: r.brand,
      pcs_per_ctn: r.pcs && r.pcs > 0 ? r.pcs : null, retail_price: 1, is_active: false });
  }
  for (let i = 0; i < add.length; i += 100) {
    const part = add.slice(i, i + 100);
    const ins = await db.from('products').insert(part);
    if (ins.error) throw ins.error;
    // No ₹1 wholesale rates: without a category rate a dealer sees the retail price (v_catalogue), so the
    // real retail price the owner sets later is the one everybody sees until category rates are filled in.
    const del = await db.from('product_prices').delete().in('product_id', part.map((x) => x.id));
    if (del.error) throw del.error;
  }
  return { added: add.length, skipped };
}

/** One product's photos, exactly like Products → "Photos by code" (form: code, big_1 + small_1 …). */
async function photos(form: FormData) {
  const db = serviceClient();
  const code = String(form.get('code') ?? '').trim();
  const { data: prod, error } = await db.from('products').select('id, code').eq('code', code).maybeSingle();
  if (error) throw error;
  if (!prod) return { code, error: 'no_product' };
  const { data: old, error: oe } = await db.from('product_images').select('id, url, sort').eq('product_id', prod.id).order('sort');
  if (oe) throw oe;
  const store = db.storage.from('media');
  const added: { url: string; thumb_url: string }[] = [];
  for (let n = 1; form.get(`big_${n}`); n++) {
    const big = Buffer.from(await (form.get(`big_${n}`) as File).arrayBuffer());
    const small = Buffer.from(await (form.get(`small_${n}`) as File).arrayBuffer());
    const base = `products/${prod.code}/${slug(prod.code)}-${createHash('sha256').update(big).digest('hex').slice(0, 12)}`;
    if (old.some((o) => o.url === `${base}.webp`)) continue;
    const opts = { contentType: 'image/webp', upsert: true, cacheControl: '31536000' };
    const a = await store.upload(`${base}.webp`, big, opts);
    if (a.error) throw a.error;
    const b = await store.upload(`${base}-300.webp`, small, opts);
    if (b.error) throw b.error;
    added.push({ url: `${base}.webp`, thumb_url: `${base}-300.webp` });
  }
  if (!added.length) return { code: prod.code, added: 0 };
  const drop = old.filter((o) => o.url.startsWith('seed/'));
  const keep = old.filter((o) => !drop.includes(o));
  const ins = await db.from('product_images').insert(added.map((a, i) => ({ product_id: prod.id, url: a.url, thumb_url: a.thumb_url, sort: i })));
  if (ins.error) throw ins.error;
  if (drop.length) { const d = await db.from('product_images').delete().in('id', drop.map((o) => o.id)); if (d.error) throw d.error; }
  for (const [i, o] of keep.entries()) { const u = await db.from('product_images').update({ sort: added.length + i }).eq('id', o.id); if (u.error) throw u.error; }
  return { code: prod.code, added: added.length };
}

export async function POST(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    if ((req.headers.get('content-type') ?? '').includes('multipart/form-data')) {
      const r = await photos(await req.formData());
      return NextResponse.json(r, { status: 'error' in r ? 404 : 200 });
    }
    const body = await req.json();
    if (body.action === 'accessories') return NextResponse.json(await accessories(body.cat, body.subs));
    if (body.action === 'products') return NextResponse.json(await products(body.rows));
    return NextResponse.json({ error: 'bad_request' }, { status: 400 });
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}

/** ?codes=a,b → for each: price, shown or hidden, sub-category, first photo; plus the Accessories category. */
export async function GET(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    const db = serviceClient();
    const codes = (req.nextUrl.searchParams.get('codes') ?? '').split(',').map((c) => c.trim()).filter(Boolean).slice(0, 500);
    const prods: { id: string; code: string; retail_price: number; is_active: boolean; subcategory_id: string }[] = [];
    for (let i = 0; i < codes.length; i += 150) {
      const { data, error } = await db.from('products').select('id, code, retail_price, is_active, subcategory_id').in('code', codes.slice(i, i + 150));
      if (error) throw error;
      prods.push(...data);
    }
    const imgs: { product_id: string; url: string; sort: number }[] = [];
    for (let i = 0; i < prods.length; i += 150) {
      const { data, error } = await db.from('product_images').select('product_id, url, sort').in('product_id', prods.slice(i, i + 150).map((p) => p.id));
      if (error) throw error;
      imgs.push(...data);
    }
    const acc = await db.from('categories').select('id, name_en, is_active').ilike('name_en', 'accessories');
    if (acc.error) throw acc.error;
    const out = prods.map((p) => ({ code: p.code, price: p.retail_price, active: p.is_active, sub: p.subcategory_id,
      photo: imgs.filter((m) => m.product_id === p.id).sort((a, b) => a.sort - b.sort)[0]?.url ?? null }));
    return NextResponse.json({ found: out.length, products: out, accessories: acc.data });
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}
