import { createHash, timingSafeEqual } from 'node:crypto';
import { NextResponse, type NextRequest } from 'next/server';
import { serviceClient } from '@/lib/supabase/server';

// TEMPORARY: one-time adding of the products read from the shop app recordings (machines and spares, at the
// recording's price, each with its photo), the spares' groups and their "Buy Spares" links, plus a photo for
// existing products that only have the placeholder. Nothing that exists is changed: a product whose code or name
// is already there is skipped. Removed right after. Only a caller holding the one-time token may use it: below is
// its SHA-256.
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';
export const maxDuration = 60;

const TOKEN_SHA256 = '2d043ef7dfeed89f79d9fed91e88fabbe23f421ae28d13d087650b0f8fecf1dd';
const POWER_TOOLS = '10000000-0000-0000-0000-000000000001';
const SPARES = '20000000-0000-0000-0000-000000000018';

function allowed(req: NextRequest) {
  const t = req.headers.get('x-import-token') ?? '';
  if (t.length < 32) return false;
  return timingSafeEqual(createHash('sha256').update(t).digest(), Buffer.from(TOKEN_SHA256, 'hex'));
}

const msg = (e: unknown) => (e instanceof Error ? e.message : String((e as { message?: string })?.message ?? e));
/** Same product id as the catalogue migration 0015 gives: md5('madina-product:' || lower(code))::uuid */
const pid = (code: string) => {
  const h = createHash('md5').update(`madina-product:${code.toLowerCase()}`).digest('hex');
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-${h.slice(12, 16)}-${h.slice(16, 20)}-${h.slice(20)}`;
};
const slug = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 40) || 'img';

type Row = { code: string; name: string; price: number; pcs: number | null; kind: 'machine' | 'spare'; sub: string; brand: string; links: string[] };

async function upload(code: string, big: File, small: File) {
  const store = serviceClient().storage.from('media');
  const b = Buffer.from(await big.arrayBuffer());
  const base = `products/${code}/${slug(code)}-${createHash('sha256').update(b).digest('hex').slice(0, 12)}`;
  const opts = { contentType: 'image/webp', upsert: true, cacheControl: '31536000' };
  const a = await store.upload(`${base}.webp`, b, opts);
  if (a.error) throw a.error;
  const c = await store.upload(`${base}-300.webp`, Buffer.from(await small.arrayBuffer()), opts);
  if (c.error) throw c.error;
  return { url: `${base}.webp`, thumb_url: `${base}-300.webp` };
}

/** Spare groups under Power Tools → Spares, like the catalogue's own (0015). */
async function groups(list: { id: string; name: string }[]) {
  const db = serviceClient();
  const have = await db.from('subcategories').select('id, name_en, parent_id');
  if (have.error) throw have.error;
  const add = list.filter((g) => !have.data.some((h) => h.id === g.id || (h.parent_id === SPARES && h.name_en.toLowerCase() === g.name.toLowerCase())));
  const sort = have.data.filter((h) => h.parent_id === SPARES).length;
  if (add.length) {
    const ins = await db.from('subcategories').insert(add.map((g, i) => ({
      id: g.id, category_id: POWER_TOOLS, parent_id: SPARES, name_en: g.name, name_hi: g.name, name_te: g.name, name_hil: g.name,
      image_url: 'seed/gear.webp', sort: sort + i + 1,
    })));
    if (ins.error) throw ins.error;
  }
  return { added: add.map((g) => g.name), existing: list.length - add.length };
}

async function product(row: Row, big: File, small: File) {
  const db = serviceClient();
  const [byCode, byName] = await Promise.all([
    db.from('products').select('code, name_en').ilike('code', row.code),
    db.from('products').select('code, name_en').ilike('name_en', row.name),
  ]);
  if (byCode.error) throw byCode.error;
  if (byName.error) throw byName.error;
  if (byCode.data.length || byName.data.length) return { code: row.code, added: false, why: 'exists', existing: [...byCode.data, ...byName.data] };
  const sub = await db.from('subcategories').select('id').eq('id', row.sub).maybeSingle();
  if (sub.error) throw sub.error;
  if (!sub.data) return { code: row.code, added: false, why: 'no_subcategory' };
  const id = pid(row.code);
  const ins = await db.from('products').insert({
    id, code: row.code, name_en: row.name, name_hil: row.name, subcategory_id: row.sub, kind: row.kind, brand: row.brand,
    pcs_per_ctn: row.pcs && row.pcs > 0 ? row.pcs : null, retail_price: row.price,
    warranty_months: row.kind === 'machine' ? 6 : null, low_stock_at: row.price >= 5000 ? 2 : 5, min_wholesale_qty: 1,
  });
  if (ins.error) throw ins.error;
  const img = await upload(row.code, big, small);
  const pi = await db.from('product_images').insert({ product_id: id, ...img, sort: 0 });
  if (pi.error) throw pi.error;
  const linked: string[] = [];
  for (const m of row.links) {
    const mp = await db.from('products').select('id').eq('code', m).eq('kind', 'machine').maybeSingle();
    if (mp.error) throw mp.error;
    if (!mp.data) continue;
    const n = await db.from('product_spares').select('spare_id', { count: 'exact', head: true }).eq('machine_id', mp.data.id);
    const l = await db.from('product_spares').upsert({ machine_id: mp.data.id, spare_id: id, sort: (n.count ?? 0) + 1 }, { onConflict: 'machine_id,spare_id', ignoreDuplicates: true });
    if (l.error) throw l.error;
    linked.push(m);
  }
  return { code: row.code, added: true, linked };
}

/** A photo for an existing product only when it has no real photo yet (just the seed/ placeholder or none). */
async function photo(code: string, big: File, small: File) {
  const db = serviceClient();
  const p = await db.from('products').select('id, code').eq('code', code).maybeSingle();
  if (p.error) throw p.error;
  if (!p.data) return { code, added: false, why: 'no_product' };
  const old = await db.from('product_images').select('id, url').eq('product_id', p.data.id);
  if (old.error) throw old.error;
  if (old.data.some((o) => !o.url.startsWith('seed/'))) return { code, added: false, why: 'has_photo' };
  const img = await upload(code, big, small);
  const ins = await db.from('product_images').insert({ product_id: p.data.id, ...img, sort: 0 });
  if (ins.error) throw ins.error;
  if (old.data.length) {
    const d = await db.from('product_images').delete().in('id', old.data.map((o) => o.id));
    if (d.error) throw d.error;
  }
  return { code, added: true };
}

export async function POST(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    if ((req.headers.get('content-type') ?? '').includes('application/json')) {
      const body = await req.json();
      if (body.action === 'groups') return NextResponse.json(await groups(body.groups));
      return NextResponse.json({ error: 'bad_request' }, { status: 400 });
    }
    const form = await req.formData();
    const big = form.get('big') as File | null, small = form.get('small') as File | null;
    if (!big || !small) return NextResponse.json({ error: 'no_files' }, { status: 400 });
    if (form.get('row')) return NextResponse.json(await product(JSON.parse(String(form.get('row'))), big, small));
    if (form.get('photo_code')) return NextResponse.json(await photo(String(form.get('photo_code')), big, small));
    return NextResponse.json({ error: 'bad_request' }, { status: 400 });
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}

/** ?codes=a,b → each product with its price, shown or hidden, group, first photo and "Buy Spares" machines. */
export async function GET(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    const db = serviceClient();
    const codes = (req.nextUrl.searchParams.get('codes') ?? '').split(',').map((c) => c.trim()).filter(Boolean).slice(0, 300);
    const out = [];
    for (let i = 0; i < codes.length; i += 100) {
      const { data, error } = await db.from('products').select('id, code, name_en, kind, brand, retail_price, is_active, pcs_per_ctn, subcategory_id').in('code', codes.slice(i, i + 100));
      if (error) throw error;
      for (const p of data) {
        const [im, ms] = await Promise.all([
          db.from('product_images').select('url, sort').eq('product_id', p.id).order('sort'),
          db.from('product_spares').select('machine:products!product_spares_machine_id_fkey(code)').eq('spare_id', p.id),
        ]);
        out.push({ ...p, id: undefined, photos: im.data?.map((x) => x.url) ?? [], machines: ms.error ? ms.error.message : ms.data.map((x) => (x.machine as unknown as { code: string } | null)?.code) });
      }
    }
    return NextResponse.json({ found: out.length, products: out });
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}
