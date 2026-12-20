'use client';
import { use, useEffect } from 'react';
import { useSearchParams } from 'next/navigation';
import { useData } from '@/lib/use-data';
import { loadChallan } from '@/lib/challan-data';
import { amountInWords, inr } from '@/lib/format';
import { mediaUrl } from '@/lib/supabase/client';
import en from '@/messages/en.json';
import hi from '@/messages/hi.json';

/** Browser-printed challan. Hindi labels print correctly here (the browser shapes Devanagari). */
export default function PrintChallan({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  const lang = useSearchParams().get('lang') === 'hi' ? 'hi' : 'en';
  const L = (lang === 'hi' ? hi : en).challanDoc as Record<string, string>;
  const { data: d } = useData(() => loadChallan(id), [id]);
  useEffect(() => { if (d) setTimeout(() => window.print(), 400); }, [d]);
  if (!d) return null;
  const c = d.customers;
  const logo = mediaUrl(d.shop.logo);
  return (
    <div lang={lang} className="bg-white text-[#1B1712] min-h-dvh p-8 print:p-0 max-w-[800px] mx-auto text-[13px]" style={{ fontFamily: lang === 'hi' ? 'Mukta, Plex, sans-serif' : 'Plex, sans-serif' }}>
      <style>{`@page { size: A4; margin: 14mm; } html,body{background:#fff!important}`}</style>
      <div className="flex justify-between items-start">
        <div className="flex gap-3 items-center">
          {logo && <img src={logo} alt="" className="w-14 h-14 object-contain" />}
          <div>
            <div style={{ fontFamily: '"Big Shoulders"', fontSize: 30, fontWeight: 800, textTransform: 'uppercase', lineHeight: 1 }}>{d.shop.name}</div>
            <div className="h-1 w-10 bg-[#C2410C] my-1" />
            <div className="max-w-[340px]">{d.shop.address}</div>
          </div>
        </div>
        <div className="text-right">{d.shop.gstin && <div>GSTIN {d.shop.gstin}</div>}{d.shop.phone && <div>{L.phone} {d.shop.phone}</div>}</div>
      </div>
      <div className="text-center my-3 py-1 border-y border-[#1B1712]" style={{ fontFamily: lang === 'hi' ? 'Mukta' : '"Big Shoulders"', fontSize: 20, fontWeight: 800, letterSpacing: lang === 'hi' ? 0 : 1 }}>{L.title}</div>
      <div className="flex gap-3 mb-3">
        <div className="flex-1 border border-[#D2C3A6] rounded p-2">
          <div className="text-[#746A5A] text-[11px]">{L.to}</div>
          <div className="font-bold text-[15px]">{c.firm_name ?? c.owner_name}</div>
          {c.firm_name && <div>{c.owner_name}</div>}
          <div>{[c.address, c.city, c.state, c.pincode].filter(Boolean).join(', ')}</div>
          {c.gstin && <div>GSTIN {c.gstin}</div>}
          {c.phone && <div>{L.phone} {c.phone}</div>}
          <div>{L.customerCode} #{c.customer_code}</div>
        </div>
        <div className="w-[220px] border border-[#D2C3A6] rounded p-2">
          <div className="text-[#746A5A] text-[11px]">{L.challanNo}</div><div className="font-bold" style={{ fontFamily: 'JetMono' }}>{d.challan_no}</div>
          <div className="text-[#746A5A] text-[11px] mt-1">{L.date}</div><div>{new Date(d.date).toLocaleDateString('en-IN', { day: '2-digit', month: 'short', year: 'numeric' })}</div>
          {d.bookingNos.length > 0 && <><div className="text-[#746A5A] text-[11px] mt-1">{L.bookings}</div><div>{d.bookingNos.map((n) => `#${n}`).join(', ')}</div></>}
        </div>
      </div>
      <table className="w-full border-collapse">
        <thead><tr className="bg-[#1B1712] text-[#F5EEE1] text-left">
          {[L.sn, L.code, L.product, L.qty, L.rate, L.amount].map((h, i) => <th key={i} className={`px-1.5 py-1 font-semibold ${i >= 3 ? 'text-right' : ''}`}>{h}</th>)}
        </tr></thead>
        <tbody>{d.items.map((it, i) => (
          <tr key={i} className="border-b border-[#D2C3A6] break-inside-avoid">
            <td className="px-1.5 py-1">{i + 1}</td><td className="px-1.5 py-1" style={{ fontFamily: 'JetMono', fontSize: 11 }}>{it.code}</td><td className="px-1.5 py-1">{it.name}</td>
            <td className="px-1.5 py-1 text-right">{it.qty}</td><td className="px-1.5 py-1 text-right">{inr(it.rate)}</td><td className="px-1.5 py-1 text-right">{inr(it.amount)}</td>
          </tr>))}</tbody>
      </table>
      <div className="flex justify-end mt-2"><div className="w-[260px]">
        <div className="flex justify-between"><span>{L.totalQty}</span><span>{d.total_qty}</span></div>
        <div className="flex justify-between"><span>{L.amount}</span><span>{inr(d.total_amount)}</span></div>
        {Number(d.discount_amt) > 0 && <div className="flex justify-between"><span>{L.discount}</span><span>−{inr(d.discount_amt)}</span></div>}
        <div className="flex justify-between font-bold border-t border-[#1B1712] mt-1 pt-1"><span>{L.net}</span><span className="text-[#B43C0A]">{inr(d.net_amount)}</span></div>
      </div></div>
      <div className="mt-2"><span className="text-[#746A5A]">{L.inWords}: </span>{amountInWords(Number(d.net_amount))}</div>
      {(d.transport || d.vehicle_no || d.lr_no || d.notes) && (
        <div className="border border-[#D2C3A6] rounded p-2 mt-3 flex flex-wrap gap-x-6">
          {d.transport && <span>{L.transport}: {d.transport}</span>}{d.vehicle_no && <span>{L.vehicle}: {d.vehicle_no}</span>}{d.lr_no && <span>{L.lr}: {d.lr_no}</span>}
          {d.notes && <div className="w-full">{L.notes}: {d.notes}</div>}
        </div>
      )}
      <div className="flex justify-between mt-14">
        <div className="w-[220px] border-t border-[#1B1712] pt-1">{L.receiver}</div>
        <div className="w-[220px] border-t border-[#1B1712] pt-1 text-right">{L.for} {d.shop.name}</div>
      </div>
      {d.is_cancelled && <div className="fixed top-1/3 left-1/2 -translate-x-1/2 -rotate-[28deg] text-[80px] font-extrabold text-[#B42318] opacity-25 border-[6px] border-[#B42318] px-6 pointer-events-none" style={{ fontFamily: '"Big Shoulders"' }}>CANCELLED</div>}
      <div className="text-center mt-6 print:hidden"><button onClick={() => window.print()} className="h-11 px-6 rounded-[10px] bg-[#1B1712] text-[#F5EEE1] font-semibold">{L.print}</button></div>
    </div>
  );
}
