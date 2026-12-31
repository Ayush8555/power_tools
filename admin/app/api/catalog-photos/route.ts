import { createHash, timingSafeEqual } from 'node:crypto';
import { NextResponse, type NextRequest } from 'next/server';
import { serviceClient } from '@/lib/supabase/server';

// TEMPORARY: one-time check that every product code and name is different, and the renames of migration 0036
// (the live server gets migrations only when the owner runs the deploy), removed right after.
// Only a caller holding the one-time token may use it: below is its SHA-256.
export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';
export const maxDuration = 60;

const TOKEN_SHA256 = '8f76b4d5a1eb03f296a8bb092b6b394026a009449830fb99912b09f213d976be';

function allowed(req: NextRequest) {
  const t = req.headers.get('x-import-token') ?? '';
  if (t.length < 32) return false;
  return timingSafeEqual(createHash('sha256').update(t).digest(), Buffer.from(TOKEN_SHA256, 'hex'));
}

const msg = (e: unknown) => (e instanceof Error ? e.message : String((e as { message?: string })?.message ?? e));

/** The same list as supabase/migrations/0036_unique_product_names.sql: code, name as first loaded, new name, new brand. */
const RENAMES: [string, string, string, string | null][] = [
  ['5103', 'ROTARY HAMMER 20MM', 'ROTARY HAMMER 20MM VERTIGO GOLD', 'Vertigo Gold'],
  ['5151', 'ROTARY HAMMER 4-26', 'ROTARY HAMMER 4-26 VERTIGO GOLD', 'Vertigo Gold'],
  ['5104', 'ROTARY HAMMER 26MM', 'ROTARY HAMMER 26MM VERTIGO GOLD', 'Vertigo Gold'],
  ['5129', 'DEMOLITION HAMMER 5KG', 'DEMOLITION HAMMER 5KG VERTIGO GOLD', 'Vertigo Gold'],
  ['5117', 'DEMOLITION HAMMER PH65', 'DEMOLITION HAMMER PH65 VERTIGO GOLD', 'Vertigo Gold'],
  ['5105', 'ELECTRIC CHAIN GRINDER', 'ELECTRIC CHAIN GRINDER VERTIGO GOLD', 'Vertigo Gold'],
  ['M714', 'TRIMMER LINE 4.5MM X 1LB SQUARE SUPER STEEL', 'TRIMMER LINE 4.5MM X 1LB SQUARE SUPER STEEL (M714)', null],
];

type Row = { id: string; code: string; name_en: string; name_hil: string | null; brand: string | null; is_active: boolean };

async function all(): Promise<Row[]> {
  const db = serviceClient();
  const out: Row[] = [];
  for (let from = 0; ; from += 1000) {
    const { data, error } = await db.from('products').select('id, code, name_en, name_hil, brand, is_active').order('code').range(from, from + 999);
    if (error) throw error;
    out.push(...data);
    if (data.length < 1000) return out;
  }
}

const norm = (s: string) => s.toUpperCase().replace(/[^A-Z0-9]+/g, ' ').trim();
function dupes(rows: Row[], key: (r: Row) => string) {
  const m = new Map<string, Row[]>();
  for (const r of rows) m.set(key(r), [...(m.get(key(r)) ?? []), r]);
  return [...m.values()].filter((g) => g.length > 1).map((g) => g.map((r) => ({ code: r.code, name: r.name_en, brand: r.brand, active: r.is_active })));
}

/** Every product: same code (ignoring case and spaces), same name (ignoring case, spaces and punctuation). */
export async function GET(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    const rows = await all();
    return NextResponse.json({
      products: rows.length,
      sameCode: dupes(rows, (r) => r.code.trim().toLowerCase()),
      sameName: dupes(rows, (r) => norm(r.name_en)),
      targets: RENAMES.map(([code]) => rows.find((r) => r.code === code) ?? { code, missing: true }),
    });
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}

/** The renames of migration 0036, only where the name is still exactly as first loaded. */
export async function POST(req: NextRequest) {
  if (!allowed(req)) return NextResponse.json({ error: 'forbidden' }, { status: 403 });
  try {
    const db = serviceClient();
    const done: { code: string; result: string }[] = [];
    for (const [code, oldName, newName, brand] of RENAMES) {
      const { data: p, error } = await db.from('products').select('id, name_en, name_hil, brand').eq('code', code).maybeSingle();
      if (error) throw error;
      if (!p) { done.push({ code, result: 'missing' }); continue; }
      if (p.name_en !== oldName) { done.push({ code, result: p.name_en === newName ? 'already' : `kept: ${p.name_en}` }); continue; }
      const u = await db.from('products').update({
        name_en: newName,
        name_hil: p.name_hil === oldName ? newName : p.name_hil,
        brand: brand && p.brand === 'Super Steel' ? brand : p.brand,
      }).eq('id', p.id).eq('name_en', oldName);
      if (u.error) throw u.error;
      done.push({ code, result: 'renamed' });
    }
    return NextResponse.json({ done });
  } catch (e) {
    return NextResponse.json({ error: msg(e) }, { status: 500 });
  }
}
