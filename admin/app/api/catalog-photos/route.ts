import { createHash, timingSafeEqual } from 'node:crypto';
import { NextResponse, type NextRequest } from 'next/server';
import { serviceClient } from '@/lib/supabase/server';

// TEMPORARY: one-time adding of one product from the shop app recording (GREATMAX DEMOLITION HAMMER 5KG, P027,
// at the recording's price). Removed right after. Only a caller holding the one-time token may use it: below is
// its SHA-256.
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

const TOKEN_SHA256 = '3e7a082b883215600b7b0654641339cf21dd44dc08299099b59eff0028e209ab';
const SUB_ID = '20000000-0000-0000-0000-000000000006'; // Power Tools / Demolition Hammers
const CODE = 'P027';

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

async function state() {
  const db = serviceClient();
  const p = await db.from('products').select('id, code, name_en, brand, kind, retail_price, is_active, pcs_per_ctn, subcategory_id, warranty_months').ilike('code', CODE);
  if (p.error) throw p.error;
  const n = await db.from('products').select('id', { count: 'exact', head: true }).ilike('name_en', 'GREATMAX DEMOLITION HAMMER 5KG');
  if (n.error) throw n.error;
  const id = p.data[0]?.id;
  const [img, pr] = id
    ? await Promise.all([db.from('product_images').select('url').eq('product_id', id), db.from('product_prices').select('price').eq('product_id', id)])
    : [{ data: [] }, { data: [] }];
  return { product: p.data[0] ?? null, sameName: n.count, images: img.data?.length ?? 0, wholesaleRates: pr.data?.length ?? 0 };
}

export async function POST(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    const db = serviceClient();
    const before = await state();
    if (before.product || before.sameName) return NextResponse.json({ added: false, why: 'exists', ...before });
    const sub = await db.from('subcategories').select('id, image_url').eq('id', SUB_ID).single();
    if (sub.error) throw sub.error;
    const id = pid(CODE);
    const ins = await db.from('products').insert({
      id, code: CODE, name_en: 'GREATMAX DEMOLITION HAMMER 5KG', name_hil: 'GREATMAX DEMOLITION HAMMER 5KG', subcategory_id: SUB_ID,
      kind: 'machine', brand: 'Greatmax', pcs_per_ctn: null, retail_price: 4797, warranty_months: 6, low_stock_at: 5, min_wholesale_qty: 1,
    });
    if (ins.error) throw ins.error;
    // Like every catalogue product without its own photo: the sub-category illustration until a real photo is uploaded.
    if (sub.data.image_url) {
      const im = await db.from('product_images').insert({ product_id: id, url: sub.data.image_url, thumb_url: sub.data.image_url, sort: 0 });
      if (im.error) throw im.error;
    }
    return NextResponse.json({ added: true, ...(await state()) });
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}

export async function GET(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    return NextResponse.json(await state());
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}
