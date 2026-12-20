'use client';
import { Suspense, useEffect, useState } from 'react';
import { useSearchParams } from 'next/navigation';
import { useTranslations } from 'next-intl';
import QRCode from 'qrcode';
import { sb } from '@/lib/supabase/client';
import { useShopName } from '@/lib/shop';

/** QR labels (A4, 3 × 8). The QR holds the product code: the app's scanner opens the product. */
export default function Page() { return <Suspense><Labels /></Suspense>; }
function Labels() {
  const t = useTranslations('prod');
  const shop = useShopName().toUpperCase();
  const ids = (useSearchParams().get('ids') ?? '').split(',').filter(Boolean);
  const [rows, setRows] = useState<{ id: string; code: string; name_en: string; brand: string | null; qr: string }[] | null>(null);
  const [copies, setCopies] = useState(1);
  useEffect(() => {
    sb().from('products').select('id, code, name_en, brand').in('id', ids).order('code').then(async ({ data }) => {
      setRows(await Promise.all((data ?? []).map(async (p) => ({ ...p, qr: await QRCode.toDataURL(p.code, { margin: 0, width: 240, errorCorrectionLevel: 'M' }) }))));
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  if (!rows) return null;
  const all = rows.flatMap((r) => Array.from({ length: copies }, () => r));
  return (
    <div className="bg-white text-[#1B1712] min-h-dvh">
      <style>{`@page { size: A4; margin: 8mm; } html,body{background:#fff!important}`}</style>
      <div className="print:hidden flex items-center gap-3 p-4 border-b">
        <label className="flex items-center gap-2">{t('copies')} <input type="number" min={1} max={50} value={copies} onChange={(e) => setCopies(Math.max(1, Number(e.target.value)))} className="w-20 h-11 border rounded-[10px] px-2" /></label>
        <button onClick={() => window.print()} className="h-11 px-6 rounded-[10px] bg-[#1B1712] text-[#F5EEE1] font-semibold">{t('print')}</button>
      </div>
      <div className="grid grid-cols-3 gap-[2mm] p-4 print:p-0">
        {all.map((r, i) => (
          <div key={i} className="border border-[#D2C3A6] rounded-[2mm] h-[34mm] p-[2mm] flex gap-[2mm] items-center break-inside-avoid">
            <img src={r.qr} alt="" className="w-[28mm] h-[28mm]" />
            <div className="min-w-0">
              <div style={{ fontFamily: 'JetMono', fontWeight: 700, fontSize: 15 }}>#{r.code}</div>
              <div className="text-[10px] font-bold uppercase leading-tight line-clamp-3">{r.name_en}</div>
              {r.brand && <div className="text-[9px] text-[#746A5A]">{r.brand}</div>}
              <div className="text-[8px] mt-0.5 tracking-wider" style={{ fontFamily: '"Big Shoulders"' }}>{shop}</div>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}
