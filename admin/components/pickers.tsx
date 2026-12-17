'use client';
import { useEffect, useState } from 'react';
import { useTranslations } from 'next-intl';
import { X } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { useDebounced } from '@/lib/use-data';
import { SearchBox, Thumb, cx } from './ui';

export type PickedCustomer = { id: string; customer_code: number; firm_name: string | null; owner_name: string; phone: string | null; city: string | null; type: string; price_category_id: string | null; special_discount_pct: number };
export type PickedProduct = { id: string; code: string; name_en: string; retail_price: number; stock_qty: number; thumb: string | null };

function useSearch<T>(table: string, cols: string, build: (q: string) => string | null, extra?: (qb: any) => any) { // eslint-disable-line @typescript-eslint/no-explicit-any
  const [q, setQ] = useState(''); const dq = useDebounced(q.trim(), 250);
  const [hits, setHits] = useState<T[]>([]);
  useEffect(() => {
    if (dq.length < 1) { setHits([]); return; }
    let live = true;
    const f = build(dq);
    let qb = sb().from(table).select(cols).limit(8);
    if (f) qb = qb.or(f);
    if (extra) qb = extra(qb);
    qb.then(({ data }: { data: unknown }) => { if (live) setHits((data as T[]) ?? []); });
    return () => { live = false; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [dq]);
  return { q, setQ, hits };
}
const clean = (s: string) => s.replace(/^#/, '').replace(/[%,()]/g, ' ');

export function CustomerPicker({ onPick, placeholder }: { onPick: (c: PickedCustomer) => void; placeholder?: string }) {
  const t = useTranslations('pick');
  const s = useSearch<PickedCustomer>('admin_customers', 'id, customer_code, firm_name, owner_name, phone, city, type, price_category_id, special_discount_pct',
    (q) => `search_text.ilike.%${clean(q).toLowerCase()}%`, (qb) => qb.eq('status', 'active'));
  return <Results value={s.q} onChange={s.setQ} placeholder={placeholder ?? t('customer')} hits={s.hits} render={(c) => (
    <><span className="font-semibold">{c.firm_name ?? c.owner_name}</span> <span className="code text-muted">#{c.customer_code}</span><span className="block text-[13px] text-text2">{[c.phone, c.city].filter(Boolean).join(' · ')}</span></>
  )} onPick={(c) => { onPick(c); s.setQ(''); }} />;
}

export function ProductPicker({ onPick, placeholder }: { onPick: (p: PickedProduct) => void; placeholder?: string }) {
  const t = useTranslations('pick');
  const s = useSearch<PickedProduct>('admin_products', 'id, code, name_en, retail_price, stock_qty, thumb',
    (q) => `code.ilike.${clean(q)}%,name_en.ilike.%${clean(q)}%`, (qb) => qb.eq('is_active', true).order('code'));
  return <Results value={s.q} onChange={s.setQ} placeholder={placeholder ?? t('product')} hits={s.hits} render={(p) => (
    <span className="flex items-center gap-3"><Thumb path={p.thumb} size={36} /><span><span className="code text-accent">#{p.code}</span> <span className="font-semibold">{p.name_en}</span><span className="block text-[13px] text-text2">{t('stockN', { n: p.stock_qty })}</span></span></span>
  )} onPick={(p) => { onPick(p); s.setQ(''); }} />;
}

function Results<T extends { id: string }>({ value, onChange, placeholder, hits, render, onPick }: { value: string; onChange: (v: string) => void; placeholder: string; hits: T[]; render: (x: T) => React.ReactNode; onPick: (x: T) => void }) {
  const [sel, setSel] = useState(0);
  return (
    <div className="relative" onKeyDown={(e) => {
      if (!hits.length) return;
      if (e.key === 'ArrowDown') { e.preventDefault(); setSel((x) => Math.min(x + 1, hits.length - 1)); }
      if (e.key === 'ArrowUp') { e.preventDefault(); setSel((x) => Math.max(x - 1, 0)); }
      if (e.key === 'Enter') { e.preventDefault(); onPick(hits[sel]); }
    }}>
      <SearchBox value={value} onChange={(v) => { onChange(v); setSel(0); }} placeholder={placeholder} />
      {value && hits.length > 0 && (
        <div className="absolute left-0 right-0 top-12 bg-surface border border-line rounded-card z-40 shadow-[0_8px_24px_rgba(0,0,0,.12)] overflow-hidden">
          {hits.map((h, i) => (
            <button key={h.id} type="button" onMouseEnter={() => setSel(i)} onClick={() => onPick(h)} className={cx('w-full text-left px-3 py-2 min-h-12', i === sel && 'bg-surface2')}>{render(h)}</button>
          ))}
        </div>
      )}
    </div>
  );
}

export function PickedChips<T extends { id: string }>({ items, label, onRemove }: { items: T[]; label: (x: T) => string; onRemove: (id: string) => void }) {
  return (
    <div className="flex flex-wrap gap-2 mt-2">
      {items.map((x) => (
        <span key={x.id} className="inline-flex items-center gap-1 h-9 pl-3 pr-1 rounded-chip bg-surface2 text-sm font-medium">
          {label(x)}<button type="button" onClick={() => onRemove(x.id)} className="w-7 h-7 inline-flex items-center justify-center" aria-label="remove"><X size={14} /></button>
        </span>
      ))}
    </div>
  );
}
