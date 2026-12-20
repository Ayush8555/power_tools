'use client';
import { Document, Page, StyleSheet, Text, View, pdf } from '@react-pdf/renderer';
import { registerFonts } from './challan-pdf';

const s = StyleSheet.create({
  page: { fontFamily: 'Plex', fontSize: 8.5, padding: 28, color: '#1B1712' },
  shop: { fontFamily: 'Shoulders', fontSize: 16, fontWeight: 800 },
  title: { fontSize: 12, fontWeight: 700, marginTop: 2 },
  sub: { fontSize: 8.5, color: '#3D352A', marginBottom: 10 },
  row: { flexDirection: 'row', borderBottomWidth: 0.5, borderBottomColor: '#D2C3A6' },
  head: { backgroundColor: '#1B1712', color: '#F5EEE1', fontWeight: 700 },
  total: { fontWeight: 700, backgroundColor: '#DFD2BA' },
  cell: { paddingVertical: 3.5, paddingHorizontal: 4, flex: 1 },
  foot: { position: 'absolute', bottom: 14, left: 28, right: 28, fontSize: 7.5, color: '#746A5A', flexDirection: 'row', justifyContent: 'space-between' },
});

/** A plain A4 table: report title, date range, rows and an optional total row. English labels, like the challan PDF. */
export async function reportPdf(o: { shop: string; title: string; sub: string; header: string[]; rows: string[][]; total?: string[]; right: boolean[] }) {
  registerFonts();
  const wide = o.header.length > 6;
  const doc = (
    <Document title={o.title}>
      <Page size="A4" orientation={wide ? 'landscape' : 'portrait'} style={s.page}>
        <Text style={s.shop}>{o.shop.toUpperCase()}</Text>
        <Text style={s.title}>{o.title}</Text>
        <Text style={s.sub}>{o.sub}</Text>
        <View style={[s.row, s.head]} fixed>{o.header.map((h, i) => <Text key={i} style={[s.cell, o.right[i] ? { textAlign: 'right' } : {}]}>{h}</Text>)}</View>
        {o.rows.map((r, j) => <View key={j} style={s.row} wrap={false}>{r.map((c, i) => <Text key={i} style={[s.cell, o.right[i] ? { textAlign: 'right' } : {}]}>{c}</Text>)}</View>)}
        {o.total && <View style={[s.row, s.total]}>{o.total.map((c, i) => <Text key={i} style={[s.cell, o.right[i] ? { textAlign: 'right' } : {}]}>{c}</Text>)}</View>}
        <View style={s.foot} fixed><Text>{o.shop}</Text><Text render={({ pageNumber, totalPages }) => `${pageNumber} / ${totalPages}`} /></View>
      </Page>
    </Document>
  );
  return pdf(doc).toBlob();
}
