'use client';
import { Document, Font, Image, Page, StyleSheet, Text, View, pdf } from '@react-pdf/renderer';
import { sb, mediaUrl } from '@/lib/supabase/client';
import { amountInWords } from '@/lib/format';
import { loadChallan, type ChallanData } from '@/lib/challan-data';
import { saveBlob } from '@/lib/excel';

let fonts = false;
export function registerFonts() {
  if (fonts) return; fonts = true;
  const o = window.location.origin;
  Font.register({ family: 'Plex', fonts: [
    { src: `${o}/fonts/IBMPlexSans-Regular.ttf` }, { src: `${o}/fonts/IBMPlexSans-SemiBold.ttf`, fontWeight: 600 }, { src: `${o}/fonts/IBMPlexSans-Bold.ttf`, fontWeight: 700 }] });
  Font.register({ family: 'Shoulders', src: `${o}/fonts/BigShouldersDisplay-ExtraBold.ttf`, fontWeight: 800 });
  Font.register({ family: 'Mono', src: `${o}/fonts/JetBrainsMono-Bold.ttf`, fontWeight: 700 });
  Font.registerHyphenationCallback((w) => [w]);
}

// Print colours: the light tokens (PRD 2.1).
const C = { ink: '#1B1712', ink2: '#3D352A', muted: '#746A5A', line: '#D2C3A6', tint: '#F6EFE2', rust: '#B43C0A', red: '#B42318' };
const inr = (v: number) => 'Rs. ' + Number(v).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const s = StyleSheet.create({
  page: { fontFamily: 'Plex', fontSize: 9.5, color: C.ink, padding: 32, paddingBottom: 40 },
  row: { flexDirection: 'row' },
  brand: { fontFamily: 'Shoulders', fontSize: 26, fontWeight: 800, textTransform: 'uppercase' },
  title: { fontFamily: 'Shoulders', fontSize: 18, fontWeight: 800, letterSpacing: 1, textAlign: 'center', marginVertical: 10, paddingVertical: 4, borderTop: `1 solid ${C.ink}`, borderBottom: `1 solid ${C.ink}` },
  label: { color: C.muted, fontSize: 8.5 },
  box: { border: `1 solid ${C.line}`, borderRadius: 4, padding: 8 },
  th: { backgroundColor: C.ink, color: '#F5EEE1', fontWeight: 700, paddingVertical: 5, paddingHorizontal: 4, fontSize: 8.5 },
  td: { paddingVertical: 4, paddingHorizontal: 4, borderBottom: `0.5 solid ${C.line}` },
  stamp: { position: 'absolute', top: 300, left: 110, fontFamily: 'Shoulders', fontSize: 72, color: C.red, opacity: 0.25, transform: 'rotate(-28deg)', border: `4 solid ${C.red}`, paddingHorizontal: 16 },
});
const W = [22, 58, 0, 40, 64, 76]; // SN, Code, Product (flex), Qty, Rate, Amount

function ChallanDoc({ d }: { d: ChallanData }) {
  const c = d.customers;
  const logo = mediaUrl(d.shop.logo);
  return (
    <Document title={d.challan_no} author={d.shop.name}>
      <Page size="A4" style={s.page}>
        <View style={[s.row, { justifyContent: 'space-between', alignItems: 'flex-start' }]}>
          <View style={[s.row, { gap: 10, alignItems: 'center' }]}>
            {logo ? <Image src={logo} style={{ width: 48, height: 48, objectFit: 'contain' }} /> : null}
            <View>
              <Text style={s.brand}>{d.shop.name}</Text>
              <View style={{ height: 3, width: 34, backgroundColor: '#C2410C', marginVertical: 3 }} />
              <Text style={{ maxWidth: 280, color: C.ink2 }}>{d.shop.address}</Text>
            </View>
          </View>
          <View style={{ alignItems: 'flex-end' }}>
            {d.shop.gstin ? <Text><Text style={s.label}>GSTIN </Text>{d.shop.gstin}</Text> : null}
            {d.shop.phone ? <Text><Text style={s.label}>Phone </Text>{d.shop.phone}</Text> : null}
          </View>
        </View>
        <Text style={s.title}>DELIVERY CHALLAN</Text>
        <View style={[s.row, { gap: 10, marginBottom: 10 }]}>
          <View style={[s.box, { flex: 1 }]}>
            <Text style={s.label}>To</Text>
            <Text style={{ fontWeight: 700, fontSize: 11 }}>{c.firm_name ?? c.owner_name}</Text>
            {c.firm_name ? <Text>{c.owner_name}</Text> : null}
            <Text>{[c.address, c.city, c.state, c.pincode].filter(Boolean).join(', ')}</Text>
            {c.gstin ? <Text><Text style={s.label}>GSTIN </Text>{c.gstin}</Text> : null}
            {c.phone ? <Text><Text style={s.label}>Phone </Text>{c.phone}</Text> : null}
            <Text><Text style={s.label}>Customer code </Text>#{c.customer_code}</Text>
          </View>
          <View style={[s.box, { width: 190 }]}>
            <Text style={s.label}>Challan No.</Text>
            <Text style={{ fontFamily: 'Mono', fontWeight: 700, fontSize: 12 }}>{d.challan_no}</Text>
            <Text style={[s.label, { marginTop: 4 }]}>Date</Text>
            <Text>{new Date(d.date).toLocaleDateString('en-IN', { day: '2-digit', month: 'short', year: 'numeric' })}</Text>
            {d.bookingNos.length ? <><Text style={[s.label, { marginTop: 4 }]}>Booking ID(s)</Text><Text>{d.bookingNos.map((n) => '#' + n).join(', ')}</Text></> : null}
          </View>
        </View>
        <View style={s.row} fixed>
          {['SN', 'Code', 'Product', 'Qty', 'Rate', 'Amount'].map((h, i) => (
            <Text key={h} style={[s.th, W[i] ? { width: W[i] } : { flex: 1 }, i >= 3 ? { textAlign: 'right' } : {}]}>{h}</Text>
          ))}
        </View>
        {d.items.map((it, i) => (
          <View key={i} style={s.row} wrap={false}>
            <Text style={[s.td, { width: W[0] }]}>{i + 1}</Text>
            <Text style={[s.td, { width: W[1], fontFamily: 'Mono', fontSize: 8.5 }]}>{it.code}</Text>
            <Text style={[s.td, { flex: 1 }]}>{it.name}</Text>
            <Text style={[s.td, { width: W[3], textAlign: 'right' }]}>{it.qty}</Text>
            <Text style={[s.td, { width: W[4], textAlign: 'right' }]}>{inr(it.rate)}</Text>
            <Text style={[s.td, { width: W[5], textAlign: 'right' }]}>{inr(it.amount)}</Text>
          </View>
        ))}
        <View style={[s.row, { justifyContent: 'flex-end', marginTop: 8 }]} wrap={false}>
          <View style={{ width: 230 }}>
            {[['Total qty', String(d.total_qty)], ['Amount', inr(d.total_amount)], ...(Number(d.discount_amt) ? [['Discount', '- ' + inr(d.discount_amt)]] : [])].map(([k, v]) => (
              <View key={k} style={[s.row, { justifyContent: 'space-between', paddingVertical: 2 }]}><Text style={{ color: C.ink2 }}>{k}</Text><Text>{v}</Text></View>
            ))}
            <View style={[s.row, { justifyContent: 'space-between', paddingVertical: 4, borderTop: `1 solid ${C.ink}`, marginTop: 2 }]}>
              <Text style={{ fontWeight: 700 }}>Net amount</Text><Text style={{ fontWeight: 700, color: C.rust, fontSize: 11 }}>{inr(d.net_amount)}</Text>
            </View>
          </View>
        </View>
        <Text style={{ marginTop: 6 }} wrap={false}><Text style={s.label}>Amount in words: </Text>{amountInWords(Number(d.net_amount))}</Text>
        {(d.transport || d.vehicle_no || d.lr_no || d.notes) ? (
          <View style={[s.box, { marginTop: 10 }]} wrap={false}>
            <View style={[s.row, { gap: 18 }]}>
              {d.transport ? <Text><Text style={s.label}>Transport </Text>{d.transport}</Text> : null}
              {d.vehicle_no ? <Text><Text style={s.label}>Vehicle No. </Text>{d.vehicle_no}</Text> : null}
              {d.lr_no ? <Text><Text style={s.label}>LR No. </Text>{d.lr_no}</Text> : null}
            </View>
            {d.notes ? <Text style={{ marginTop: 3 }}><Text style={s.label}>Notes </Text>{d.notes}</Text> : null}
          </View>
        ) : null}
        <View style={[s.row, { justifyContent: 'space-between', marginTop: 40 }]} wrap={false}>
          <View style={{ width: 200, borderTop: `1 solid ${C.ink}`, paddingTop: 4 }}><Text>Receiver&apos;s signature</Text></View>
          <View style={{ width: 200, borderTop: `1 solid ${C.ink}`, paddingTop: 4, alignItems: 'flex-end' }}><Text>For {d.shop.name}</Text></View>
        </View>
        {d.is_cancelled ? <Text style={s.stamp} fixed>CANCELLED</Text> : null}
        <Text style={{ position: 'absolute', bottom: 18, left: 32, right: 32, fontSize: 7.5, color: C.muted, textAlign: 'center' }} fixed
          render={({ pageNumber, totalPages }) => `${d.challan_no} · Page ${pageNumber} of ${totalPages}`} />
      </Page>
    </Document>
  );
}

export async function challanBlob(id: string) {
  registerFonts();
  const d = await loadChallan(id);
  return { blob: await pdf(<ChallanDoc d={d} />).toBlob(), d };
}

/** Make the PDF, keep it in the private documents bucket and link it to the challan (customer sees it if visible). */
export async function storeChallanPdf(id: string) {
  const { blob, d } = await challanBlob(id);
  const path = `challans/${d.challan_no}.pdf`;
  const { error } = await sb().storage.from('documents').upload(path, blob, { upsert: true, contentType: 'application/pdf' });
  if (error) throw error;
  if (d.pdf_url !== path) await sb().from('challans').update({ pdf_url: path }).eq('id', id);
  return { path, d };
}

export async function openChallanPdf(id: string, download = true) {
  const { blob, d } = await challanBlob(id);
  if (download) saveBlob(blob, `${d.challan_no}.pdf`);
  else window.open(URL.createObjectURL(blob), '_blank');
}

/** WhatsApp with a 7-day link to the PDF. */
export async function shareChallanWhatsApp(id: string) {
  const w = window.open('', '_blank'); // open now so the browser does not block it
  const { path, d } = await storeChallanPdf(id);
  const { data, error } = await sb().storage.from('documents').createSignedUrl(path, 7 * 24 * 3600);
  if (error || !data) { w?.close(); throw error; }
  let ph = (d.customers.phone ?? '').replace(/\D/g, ''); if (ph.length === 10) ph = '91' + ph;
  const text = `${d.shop.name}\nDelivery Challan ${d.challan_no}${d.bookingNos.length ? ` (Booking ${d.bookingNos.map((n) => '#' + n).join(', ')})` : ''}\n${data.signedUrl}`;
  const url = `https://wa.me/${ph}?text=${encodeURIComponent(text)}`;
  if (w) w.location.href = url; else window.location.href = url;
}
