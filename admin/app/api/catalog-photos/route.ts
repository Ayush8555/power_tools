import { createHash, timingSafeEqual } from 'node:crypto';
import { NextResponse, type NextRequest } from 'next/server';
import { serviceClient } from '@/lib/supabase/server';

// TEMPORARY: one-time upload of the Super Steel catalogue photos, removed again right after.
// Puts photos on products by code, exactly like Products → "Photos by code" does in the browser:
// content-hash file names under products/<code>/, the new photo first, seed/ placeholders removed,
// older real photos kept after it, nothing added twice.
// Only a caller holding the one-time token may use it: below is its SHA-256, the token itself is in no file.
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';
export const maxDuration = 60;

const TOKEN_SHA256 = '5b98a4fbfc851e5848ec4e6ae80c8b4086482dcc815491cf7e8f030b0b73612e';

function allowed(req: NextRequest) {
  const t = req.headers.get('x-import-token') ?? '';
  if (t.length < 32) return false;
  return timingSafeEqual(createHash('sha256').update(t).digest(), Buffer.from(TOKEN_SHA256, 'hex'));
}

const slug = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 40) || 'img';
const fail = (code: string, error: string, status = 500) => NextResponse.json({ code, error }, { status });

async function product(code: string) {
  const db = serviceClient();
  for (const c of [code, code.toUpperCase()]) {
    const { data, error } = await db.from('products').select('id, code').eq('code', c).maybeSingle();
    if (error) throw error;
    if (data) return data;
  }
  return null;
}

/** form: code, big_1 + small_1 (+ big_2 + small_2 …): WebP files, big = up to 1200 px, small = 300 px. */
export async function POST(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  const form = await req.formData();
  const code = String(form.get('code') ?? '').trim();
  try {
    const db = serviceClient();
    const prod = await product(code);
    if (!prod) return fail(code, 'no_product', 404);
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
    if (!added.length) return NextResponse.json({ code: prod.code, added: 0, dropped: 0, kept: old.length });
    const drop = old.filter((o) => o.url.startsWith('seed/'));
    const keep = old.filter((o) => !drop.includes(o));
    const ins = await db.from('product_images').insert(added.map((a, i) => ({ product_id: prod.id, url: a.url, thumb_url: a.thumb_url, sort: i })));
    if (ins.error) throw ins.error;
    if (drop.length) {
      const d = await db.from('product_images').delete().in('id', drop.map((o) => o.id));
      if (d.error) throw d.error;
    }
    for (const [i, o] of keep.entries()) {
      const u = await db.from('product_images').update({ sort: added.length + i }).eq('id', o.id);
      if (u.error) throw u.error;
    }
    return NextResponse.json({ code: prod.code, added: added.length, dropped: drop.length, kept: keep.length });
  } catch (e) {
    return fail(code, e instanceof Error ? e.message : String((e as { message?: string })?.message ?? e));
  }
}

/** ?codes=a,b,c → each product's first photo (null = none), and whether the public file of the first few answers. */
export async function GET(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    const db = serviceClient();
    const codes = (req.nextUrl.searchParams.get('codes') ?? '').split(',').map((c) => c.trim()).filter(Boolean).slice(0, 500);
    const prods: { id: string; code: string }[] = [];
    for (let i = 0; i < codes.length; i += 150) {
      const { data, error } = await db.from('products').select('id, code').in('code', codes.slice(i, i + 150));
      if (error) throw error;
      prods.push(...data);
    }
    const imgs: { product_id: string; url: string; sort: number }[] = [];
    const ids = prods.map((p) => p.id);
    for (let i = 0; i < ids.length; i += 150) {
      const { data, error } = await db.from('product_images').select('product_id, url, sort').in('product_id', ids.slice(i, i + 150));
      if (error) throw error;
      imgs.push(...data);
    }
    const first: Record<string, string | null> = {};
    for (const p of prods) first[p.code] = imgs.filter((m) => m.product_id === p.id).sort((a, b) => a.sort - b.sort)[0]?.url ?? null;
    const served: Record<string, number> = {};
    for (const [c, u] of Object.entries(first).filter(([, u]) => u).slice(0, 5)) {
      const r = await fetch(`${process.env.NEXT_PUBLIC_SUPABASE_URL}/storage/v1/object/public/media/${u}`, { method: 'HEAD', cache: 'no-store' });
      served[c] = r.status;
    }
    return NextResponse.json({ found: prods.length, first, served });
  } catch (e) {
    return fail('', e instanceof Error ? e.message : String((e as { message?: string })?.message ?? e));
  }
}
