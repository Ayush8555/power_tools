import { createHash, timingSafeEqual } from 'node:crypto';
import { NextResponse, type NextRequest } from 'next/server';
import { serviceClient } from '@/lib/supabase/server';

// TEMPORARY: one-time change of the category and sub-category pictures to Super Steel catalogue photos,
// removed again right after. Only a caller holding the one-time token may use it: below is its SHA-256,
// the token itself is in no file.
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';
export const maxDuration = 60;

const TOKEN_SHA256 = '8f6cf2ccfbf49ebbef4d3091eb6c2334210019179c7248467c0dcb6919c45c43';

function allowed(req: NextRequest) {
  const t = req.headers.get('x-import-token') ?? '';
  if (t.length < 32) return false;
  return timingSafeEqual(createHash('sha256').update(t).digest(), Buffer.from(TOKEN_SHA256, 'hex'));
}

const slug = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 40) || 'img';
const msg = (e: unknown) => (e instanceof Error ? e.message : String((e as { message?: string })?.message ?? e));

/** form: kind (category | subcategory), id, name (must equal the row's English name), file (WebP). */
export async function POST(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  const form = await req.formData();
  const kind = String(form.get('kind') ?? '');
  const id = String(form.get('id') ?? '');
  const name = String(form.get('name') ?? '');
  const table = kind === 'category' ? 'categories' : kind === 'subcategory' ? 'subcategories' : null;
  if (!table || !id || !form.get('file')) return NextResponse.json({ id, error: 'bad_request' }, { status: 400 });
  const col = table === 'categories' ? 'icon_url' : 'image_url';
  try {
    const db = serviceClient();
    const { data: row, error } = await db.from(table).select(`id, name_en, ${col}`).eq('id', id).maybeSingle();
    if (error) throw error;
    if (!row) return NextResponse.json({ id, error: 'not_found' }, { status: 404 });
    const r = row as unknown as Record<string, string | null>;
    if (r.name_en !== name) return NextResponse.json({ id, error: 'name_mismatch', live: r.name_en }, { status: 409 });
    const bytes = Buffer.from(await (form.get('file') as File).arrayBuffer());
    const path = `categories/${slug(name)}-${createHash('sha256').update(bytes).digest('hex').slice(0, 12)}.webp`;
    if (r[col] === path) return NextResponse.json({ id, name, old: r[col], now: path, changed: false });
    const up = await db.storage.from('media').upload(path, bytes, { contentType: 'image/webp', upsert: true, cacheControl: '31536000' });
    if (up.error) throw up.error;
    const u = await db.from(table).update({ [col]: path }).eq('id', id);
    if (u.error) throw u.error;
    return NextResponse.json({ id, name, old: r[col], now: path, changed: true });
  } catch (e) {
    return NextResponse.json({ id, error: msg(e) }, { status: 500 });
  }
}

/** The live categories and sub-categories with their pictures, and whether the first few new files answer. */
export async function GET(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    const db = serviceClient();
    const c = await db.from('categories').select('id, name_en, icon_url, is_active');
    if (c.error) throw c.error;
    const s = await db.from('subcategories').select('id, name_en, category_id, parent_id, image_url, is_active');
    if (s.error) throw s.error;
    const served: Record<string, number> = {};
    for (const x of [...c.data.map((k) => k.icon_url), ...s.data.map((k) => k.image_url)].filter((u): u is string => !!u && u.startsWith('categories/')).slice(0, 5)) {
      const r = await fetch(`${process.env.NEXT_PUBLIC_SUPABASE_URL}/storage/v1/object/public/media/${x}`, { method: 'HEAD', cache: 'no-store' });
      served[x] = r.status;
    }
    return NextResponse.json({ categories: c.data, subcategories: s.data, served });
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}
