import { createHash, timingSafeEqual } from 'node:crypto';
import { NextResponse, type NextRequest } from 'next/server';
import { serviceClient } from '@/lib/supabase/server';

// TEMPORARY: one-time adding of the catalogue products from the newer Super Steel catalogue (hidden, ₹1 placeholder
// price, no wholesale rates) and filling in catalogue details (specs, Pcs/CTN) where a product has none yet.
// Nothing the shop has already filled in is overwritten. Removed right after. Only a caller holding the one-time
// token may use it: below is its SHA-256.
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';
export const maxDuration = 60;

const TOKEN_SHA256 = 'bb579d9137a81773669cacf585f261cc18de031de21feabc8c45d5ab13f5f3dd';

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

const SDS_SUB = { id: '20000000-0000-0000-0000-000000000518', name_en: 'SDS Drill Bits', name_hi: 'SDS ड्रिल बिट', name_te: 'SDS డ్రిల్ బిట్లు', name_hil: 'SDS Drill Bits', image_url: 'seed/accessories.webp', sort: 18 };

type NewProduct = { code: string; name: string; category: string; sub: string; kind: string; brand: string | null; pcs: number | null; specs: string | null };
type Detail = { code: string; specs: string; pcs: number | null };

async function products(rows: NewProduct[]) {
  const db = serviceClient();
  const acc = await db.from('categories').select('id').ilike('name_en', 'accessories').order('created_at').limit(1);
  if (acc.error) throw acc.error;
  const accId = acc.data[0]?.id as string | undefined;
  let subAdded = false;
  if (accId) {
    const have = await db.from('subcategories').select('id, name_en, category_id');
    if (have.error) throw have.error;
    if (!have.data.some((h) => h.id === SDS_SUB.id || (h.category_id === accId && h.name_en.toLowerCase() === SDS_SUB.name_en.toLowerCase()))) {
      const ins = await db.from('subcategories').insert({ ...SDS_SUB, category_id: accId, parent_id: null });
      if (ins.error) throw ins.error;
      subAdded = true;
    }
  }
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
      pcs_per_ctn: r.pcs && r.pcs > 0 ? r.pcs : null, specs_en: r.specs || null, retail_price: 1, is_active: false });
  }
  for (let i = 0; i < add.length; i += 100) {
    const part = add.slice(i, i + 100);
    const ins = await db.from('products').insert(part);
    if (ins.error) throw ins.error;
    // No ₹1 wholesale rates: without a category rate a dealer sees the retail price the owner sets later.
    const del = await db.from('product_prices').delete().in('product_id', part.map((x) => x.id));
    if (del.error) throw del.error;
  }
  return { subAdded, added: add.length, skipped };
}

/** Catalogue details: specs only where the product has none, Pcs/CTN only where it is empty. */
async function details(rows: Detail[]) {
  const db = serviceClient();
  const have: { id: string; code: string; specs_en: string | null; pcs_per_ctn: number | null }[] = [];
  for (let i = 0; i < rows.length; i += 150) {
    const { data, error } = await db.from('products').select('id, code, specs_en, pcs_per_ctn').in('code', rows.slice(i, i + 150).map((r) => r.code));
    if (error) throw error;
    have.push(...data);
  }
  let specs = 0, pcs = 0;
  const kept: string[] = [], missing: string[] = [];
  for (const r of rows) {
    const p = have.find((h) => h.code === r.code);
    if (!p) { missing.push(r.code); continue; }
    const patch: { specs_en?: string; pcs_per_ctn?: number } = {};
    if (!p.specs_en?.trim()) patch.specs_en = r.specs; else kept.push(r.code);
    if (p.pcs_per_ctn == null && r.pcs && r.pcs > 0) patch.pcs_per_ctn = r.pcs;
    if (!Object.keys(patch).length) continue;
    const u = await db.from('products').update(patch).eq('id', p.id);
    if (u.error) throw u.error;
    if (patch.specs_en) specs++;
    if (patch.pcs_per_ctn) pcs++;
  }
  return { specs, pcs, keptShopSpecs: kept, missing };
}

export async function POST(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    const body = await req.json();
    if (body.action === 'products') return NextResponse.json(await products(body.rows));
    if (body.action === 'details') return NextResponse.json(await details(body.rows));
    return NextResponse.json({ error: 'bad_request' }, { status: 400 });
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}

/** ?codes=a,b → each product's name, shown or hidden, price, Pcs/CTN and specs. */
export async function GET(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    const db = serviceClient();
    const codes = (req.nextUrl.searchParams.get('codes') ?? '').split(',').map((c) => c.trim()).filter(Boolean).slice(0, 500);
    const out = [];
    for (let i = 0; i < codes.length; i += 150) {
      const { data, error } = await db.from('products').select('code, name_en, is_active, retail_price, pcs_per_ctn, specs_en, subcategory_id').in('code', codes.slice(i, i + 150));
      if (error) throw error;
      out.push(...data);
    }
    return NextResponse.json({ found: out.length, products: out });
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}
