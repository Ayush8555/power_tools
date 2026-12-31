'use client';
import { useState } from 'react';
import { useTranslations } from 'next-intl';
import { FolderOpen, Images } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { fileHash, uploadProductImage } from '@/lib/images';
import { useToast } from './toast';
import { Button, Dialog, Switch, cx } from './ui';

type Product = { id: string; code: string; name_en: string };
type Img = { id: string; product_id: string; url: string; sort: number };
type Row = {
  file: File; code: string; n: number; product?: Product; stamp?: string;
  state: 'add' | 'noProduct' | 'dup' | 'have' | 'badName' | 'done' | 'failed';
};

const PHOTO = /\.(webp|jpe?g|png)$/i;
const MAX = 1200; // longest side of the big photo; the 300 px thumbnail is made as well

/** "6468.webp" -> 6468 (photo 1), "6468_2.jpg" -> 6468 (photo 2). */
function parse(name: string) {
  const base = name.replace(/\.[^.]+$/, '').trim();
  const m = base.match(/^(.+?)_(\d{1,2})$/);
  return m ? { code: m[1].trim(), n: Number(m[2]) } : { code: base, n: 1 };
}

async function inChunks<T>(items: string[], f: (part: string[]) => Promise<T[]>) {
  const out: T[] = [];
  for (let i = 0; i < items.length; i += 150) out.push(...(await f(items.slice(i, i + 150))));
  return out;
}

/** Many product photos at once, matched to products by the file name (= product code).
 *  Preview first; then each photo is uploaded like in the product editor and becomes the
 *  product's first photo. Placeholder pictures (seed/…) are removed; older real photos stay
 *  after the new one unless "replace" is on. Re-running with the same files adds nothing twice. */
export function ProductPhotosBulk({ onClose, onDone }: { onClose: () => void; onDone: () => void }) {
  const t = useTranslations('prod');
  const toast = useToast();
  const [rows, setRows] = useState<Row[] | null>(null);
  const [imgs, setImgs] = useState<Img[]>([]);
  const [replace, setReplace] = useState(false);
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState(0);

  const read = async (list: FileList | null) => {
    if (!list?.length) return;
    setBusy(true);
    try {
      // by code, then photo number; "6468.webp" before "6468_1.webp" (both are photo 1: the first one is used)
      const parsed = Array.from(list).map((file) => ({ file, ...parse(file.name) })).sort((a, b) =>
        a.code.localeCompare(b.code, undefined, { numeric: true, sensitivity: 'base' }) || a.n - b.n || a.file.name.length - b.file.name.length);
      const codes = [...new Set(parsed.flatMap((p) => [p.code, p.code.toUpperCase()]))];
      const prods = await inChunks<Product>(codes, async (part) => {
        const r = await sb().from('products').select('id, code, name_en').in('code', part);
        if (r.error) throw r.error;
        return r.data;
      });
      const byCode = new Map(prods.map((p) => [p.code.toLowerCase(), p]));
      const ids = [...new Set(prods.map((p) => p.id))];
      const old = await inChunks<Img>(ids, async (part) => {
        const r = await sb().from('product_images').select('id, product_id, url, sort').in('product_id', part);
        if (r.error) throw r.error;
        return r.data;
      });
      const seen = new Set<string>();
      const out: Row[] = [];
      for (const p of parsed) {
        if (!PHOTO.test(p.file.name) || !p.code) { out.push({ ...p, state: 'badName' }); continue; }
        const product = byCode.get(p.code.toLowerCase());
        if (!product) { out.push({ ...p, state: 'noProduct' }); continue; }
        const key = `${product.id}:${p.n}`;
        if (seen.has(key)) { out.push({ ...p, product, state: 'dup' }); continue; }
        seen.add(key);
        const stamp = await fileHash(p.file);
        const have = old.some((o) => o.product_id === product.id && o.url.includes(`-${stamp}.webp`));
        out.push({ ...p, product, stamp, state: have ? 'have' : 'add' });
      }
      setImgs(old); setRows(out);
    } catch (e) { toast.error(e); }
    setBusy(false);
  };

  const apply = async () => {
    if (!rows) return;
    setBusy(true); setProgress(0);
    const todo = rows.filter((r) => r.state === 'add');
    const groups = new Map<string, Row[]>();
    for (const r of todo) groups.set(r.product!.id, [...(groups.get(r.product!.id) ?? []), r]);
    let done = 0, ok = 0;
    for (const [pid, list] of groups) {
      list.sort((a, b) => a.n - b.n);
      try {
        const added: { url: string; thumb_url: string }[] = [];
        for (const r of list) {
          try {
            added.push(await uploadProductImage(r.file, `products/${r.product!.code}`, r.product!.code, { max: MAX, stamp: r.stamp }));
            r.state = 'done'; ok++;
          } catch (e) { r.state = 'failed'; toast.error(e); }
          done++; setProgress(Math.round((done / todo.length) * 100));
        }
        if (!added.length) continue;
        const mine = imgs.filter((o) => o.product_id === pid).sort((a, b) => a.sort - b.sort);
        const drop = mine.filter((o) => replace || o.url.startsWith('seed/'));
        const keep = mine.filter((o) => !drop.includes(o));
        const ins = await sb().from('product_images').insert(added.map((a, i) => ({ product_id: pid, url: a.url, thumb_url: a.thumb_url, sort: i })));
        if (ins.error) throw ins.error;
        if (drop.length) { const d = await sb().from('product_images').delete().in('id', drop.map((o) => o.id)); if (d.error) throw d.error; }
        for (const [i, o] of keep.entries()) {
          const u = await sb().from('product_images').update({ sort: added.length + i }).eq('id', o.id);
          if (u.error) throw u.error;
        }
      } catch (e) { toast.error(e); for (const r of list) if (r.state === 'done') { r.state = 'failed'; ok--; } }
    }
    setRows([...rows]); setBusy(false);
    toast.saved(t('bulk.done', { n: ok })); onDone();
    if (!rows.some((r) => r.state === 'failed')) onClose();
  };

  const count = (s: Row['state']) => rows?.filter((r) => r.state === s).length ?? 0;
  const ready = count('add');
  const products = new Set(rows?.filter((r) => r.state === 'add').map((r) => r.product!.id)).size;
  return (
    <Dialog open onClose={onClose} title={t('bulk.title')} wide footer={<>
      <Button variant="outline" onClick={onClose}>{t('cancel')}</Button>
      {rows && <Button busy={busy} disabled={!ready} onClick={apply}>{busy && progress ? `${progress}%` : t('bulk.apply', { n: ready })}</Button>}
    </>}>
      {!rows ? (
        <div className="grid gap-3">
          <p className="text-text2">{t('bulk.help')}</p>
          <div className="grid sm:grid-cols-2 gap-3">
            <label className="flex flex-col items-center justify-center gap-2 border-2 border-dashed border-line rounded-card p-6 cursor-pointer hover:bg-surface2">
              <Images size={24} className="text-muted" />
              <span className="font-semibold">{busy ? t('bulk.reading') : t('bulk.pickFiles')}</span><span className="text-sm text-muted">.webp / .jpg / .png</span>
              <input type="file" multiple accept=".webp,.jpg,.jpeg,.png,image/*" className="hidden" disabled={busy} onChange={(e) => read(e.target.files)} />
            </label>
            <label className="flex flex-col items-center justify-center gap-2 border-2 border-dashed border-line rounded-card p-6 cursor-pointer hover:bg-surface2">
              <FolderOpen size={24} className="text-muted" />
              <span className="font-semibold">{busy ? t('bulk.reading') : t('bulk.pickFolder')}</span><span className="text-sm text-muted">{t('bulk.folderHint')}</span>
              <input type="file" multiple className="hidden" disabled={busy} ref={(el) => { el?.setAttribute('webkitdirectory', ''); }} onChange={(e) => read(e.target.files)} />
            </label>
          </div>
        </div>
      ) : (
        <div className="grid gap-3">
          <p className="font-medium">{t('bulk.summary', { ok: ready, products, missing: count('noProduct'), skip: count('dup') + count('have') + count('badName') })}</p>
          <Switch checked={replace} onChange={setReplace} disabled={busy} label={t('bulk.replace')} />
          <p className="text-sm text-muted -mt-2">{t('bulk.replaceHint')}</p>
          <div className="overflow-auto max-h-[45dvh]">
            <table className="w-full text-[14px]">
              <thead className="sticky top-0 bg-surface"><tr className="text-left text-muted border-b border-line">
                <th className="py-2 pr-2">{t('bulk.file')}</th><th className="py-2 px-2">{t('code')}</th><th className="py-2 px-2">{t('name')}</th><th className="py-2 pl-2">{t('imp.result')}</th>
              </tr></thead>
              <tbody>{rows.map((r, i) => (
                <tr key={i} className={cx('border-b border-line', (r.state === 'noProduct' || r.state === 'failed') && 'text-danger', (r.state === 'dup' || r.state === 'have' || r.state === 'badName') && 'text-muted')}>
                  <td className="py-1.5 pr-2 break-all">{r.file.name}</td>
                  <td className="py-1.5 px-2 code">{r.product ? `#${r.product.code}` : r.code}{r.n > 1 ? ` (${r.n})` : ''}</td>
                  <td className="py-1.5 px-2">{r.product?.name_en ?? ''}</td>
                  <td className="py-1.5 pl-2">{t(`bulk.${r.state}`)}</td>
                </tr>))}</tbody>
            </table>
          </div>
        </div>
      )}
    </Dialog>
  );
}
