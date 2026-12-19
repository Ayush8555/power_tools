'use client';
import { sb } from './supabase/client';
import { must } from './use-data';
import { DEFAULT_SHOP } from '@/lib/shop-name';

export type ChallanItem = { code: string; name: string; qty: number; rate: number; amount: number };
export type ChallanData = {
  id: string; challan_no: string; date: string; items: ChallanItem[]; total_qty: number; total_amount: number; discount_amt: number; net_amount: number;
  transport: string | null; vehicle_no: string | null; lr_no: string | null; notes: string | null; pdf_url: string | null;
  visible_to_customer: boolean; is_cancelled: boolean; booking_ids: string[]; created_at: string;
  customers: { id: string; customer_code: number; firm_name: string | null; owner_name: string; address: string | null; city: string | null; state: string | null; pincode: string | null; gstin: string | null; phone: string | null };
  bookingNos: number[];
  shop: { name: string; address: string; gstin: string; phone: string; logo: string | null };
};

export async function loadChallan(id: string): Promise<ChallanData> {
  const s = sb();
  const ch = await must<Omit<ChallanData, 'bookingNos' | 'shop'>>(s.from('challans')
    .select('*, customers(id, customer_code, firm_name, owner_name, address, city, state, pincode, gstin, phone)').eq('id', id).single());
  const [bk, st] = await Promise.all([
    ch.booking_ids.length ? must<{ booking_no: number }[]>(s.from('bookings').select('booking_no').in('id', ch.booking_ids)) : Promise.resolve([]),
    must<{ key: string; value: unknown }[]>(s.from('settings').select('key, value').in('key', ['shop_name', 'address', 'gstin', 'support_phone', 'logo_url'])),
  ]);
  const g = (k: string) => (st.find((x) => x.key === k)?.value as string | null) ?? '';
  return { ...ch, bookingNos: bk.map((b) => b.booking_no).sort((a, b) => a - b),
    shop: { name: g('shop_name') || DEFAULT_SHOP, address: g('address'), gstin: g('gstin'), phone: g('support_phone'), logo: g('logo_url') || null } };
}
