'use client';
import { useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import { useTranslations } from 'next-intl';
import { Package, User, ShoppingBag } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { useDebounced } from '@/lib/use-data';
import { SearchBox, cx } from '../ui';

type Hit = { kind: 'product' | 'customer' | 'booking'; id: string; label: string; sub: string };
const href = (h: Hit) => (h.kind === 'product' ? `/products/${h.id}` : h.kind === 'customer' ? `/customers/${h.id}` : `/orders/${h.id}`);

/** Top bar search: code, name, phone or booking number (admin_search). */
export function GlobalSearch() {
  const t = useTranslations('search');
  const ts = useTranslations('status');
  const router = useRouter();
  const [q, setQ] = useState('');
  const dq = useDebounced(q.trim(), 250);
  const [hits, setHits] = useState<Hit[]>([]);
  const [open, setOpen] = useState(false);
  const [sel, setSel] = useState(0);
  const box = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (dq.length < 2) { setHits([]); return; }
    let live = true;
    sb().rpc('admin_search', { q: dq }).then(({ data }) => { if (live) { setHits((data as Hit[]) ?? []); setSel(0); setOpen(true); } });
    return () => { live = false; };
  }, [dq]);
  useEffect(() => {
    const h = (e: MouseEvent) => { if (!box.current?.contains(e.target as Node)) setOpen(false); };
    document.addEventListener('click', h); return () => document.removeEventListener('click', h);
  }, []);
  const go = (h: Hit) => { setOpen(false); setQ(''); router.push(href(h)); };
  return (
    <div ref={box} className="relative" onKeyDown={(e) => {
      if (!open || !hits.length) return;
      if (e.key === 'ArrowDown') { e.preventDefault(); setSel((s) => Math.min(s + 1, hits.length - 1)); }
      if (e.key === 'ArrowUp') { e.preventDefault(); setSel((s) => Math.max(s - 1, 0)); }
      if (e.key === 'Enter') { e.preventDefault(); go(hits[sel]); }
      if (e.key === 'Escape') setOpen(false);
    }}>
      <SearchBox value={q} onChange={(v) => { setQ(v); setOpen(true); }} placeholder={t('placeholder')} />
      {open && dq.length >= 2 && (
        <div className="absolute left-0 right-0 top-12 bg-surface border border-line rounded-card z-50 shadow-[0_8px_24px_rgba(0,0,0,.12)] overflow-hidden">
          {hits.length === 0 && <p className="p-4 text-muted">{t('none')}</p>}
          {hits.map((h, i) => {
            const Icon = h.kind === 'product' ? Package : h.kind === 'customer' ? User : ShoppingBag;
            return (
              <button key={h.kind + h.id} onMouseEnter={() => setSel(i)} onClick={() => go(h)}
                className={cx('w-full text-left flex items-center gap-3 px-4 py-2.5 min-h-12', i === sel && 'bg-surface2')}>
                <Icon size={18} className="text-muted shrink-0" />
                <span className="min-w-0 flex-1">
                  <span className={cx('block truncate font-semibold', h.kind === 'product' && 'code text-[14px]')}>{h.kind === 'product' ? '#' + h.label : h.label}</span>
                  <span className="block truncate text-[13px] text-text2">{h.kind === 'booking' ? ts(h.sub) : h.sub}</span>
                </span>
                <span className="text-xs text-muted">{t(`kind.${h.kind}`)}</span>
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}
