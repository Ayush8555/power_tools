import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/media.dart';
import '../data/models.dart';
import '../util/format.dart';

/// PDFs made on the phone: catalogue (3 price modes), booking document and challan copy.
/// Text is English: the pdf engine cannot shape Devanagari/Telugu joined letters correctly,
/// and printed documents for transport and GST stay in English (see DECISIONS.md).
abstract final class Pdfs {
  static const _ink = PdfColor.fromInt(0xFF1B1712);
  static const _kraft = PdfColor.fromInt(0xFFE9DFCC);
  static const _tile = PdfColor.fromInt(0xFFE1D4BC);
  static const _accent = PdfColor.fromInt(0xFFB43C0A);
  static const _muted = PdfColor.fromInt(0xFF746A5A);
  static const _line = PdfColor.fromInt(0xFFD2C3A6);
  static const _cream = PdfColor.fromInt(0xFFF5EEE1);

  static pw.ThemeData? _theme;
  static pw.Font? _head, _mono;

  static Future<void> _fonts() async {
    if (_theme != null) return;
    Future<pw.Font> f(String n) async => pw.Font.ttf(await rootBundle.load('assets/fonts/$n'));
    _theme = pw.ThemeData.withFont(
      base: await f('IBMPlexSans-Regular.ttf'),
      bold: await f('IBMPlexSans-Bold.ttf'),
    );
    _head = await f('BigShouldersDisplay-ExtraBold.ttf');
    _mono = await f('JetBrainsMono-Bold.ttf');
  }

  /// Downloads thumbnails in parallel (max 6 at a time); a failed image simply stays empty.
  static Future<Map<String, pw.ImageProvider>> _images(Iterable<String?> paths) async {
    final out = <String, pw.ImageProvider>{};
    final list = paths.whereType<String>().where((p) => p.isNotEmpty).toSet().toList();
    for (var i = 0; i < list.length; i += 6) {
      await Future.wait(list.skip(i).take(6).map((p) async {
        try {
          final r = await http.get(Uri.parse(mediaUrl(p)!)).timeout(const Duration(seconds: 15));
          if (r.statusCode == 200) out[p] = pw.MemoryImage(r.bodyBytes);
        } catch (_) {}
      }));
    }
    return out;
  }

  static pw.Widget _brandBar(String shop, String title, String right) => pw.Container(
        color: _ink,
        padding: const pw.EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: pw.Row(children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(shop.toUpperCase(), style: pw.TextStyle(font: _head, fontSize: 22, color: _cream)),
              pw.Text(title.toUpperCase(), style: const pw.TextStyle(fontSize: 9, color: PdfColor.fromInt(0xFFE0A46E), letterSpacing: 1)),
            ]),
          ),
          pw.Text(right, style: const pw.TextStyle(fontSize: 9, color: _cream)),
        ]),
      );

  static pw.Widget _footer(pw.Context ctx, String line) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 8),
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _line))),
        child: pw.Row(children: [
          pw.Expanded(child: pw.Text(line, style: const pw.TextStyle(fontSize: 8, color: _muted))),
          pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: _muted)),
        ]),
      );

  static pw.Widget _code(String c) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
        decoration: pw.BoxDecoration(color: _kraft, borderRadius: pw.BorderRadius.circular(3)),
        child: pw.Text('#$c', style: pw.TextStyle(font: _mono, fontSize: 8)),
      );

  /// mode: none | price | margin. Margin price = own price + margin %, rounded up to the next ₹5.
  static num marginPrice(num price, num pct) {
    final v = price * (1 + pct / 100);
    return (v / 5).ceil() * 5;
  }

  static Future<Uint8List> catalogue({
    required List<Product> products,
    required String shop,
    required String title,
    required String mode,
    required num marginPct,
    String footer = '',
    void Function(double)? progress,
  }) async {
    await _fonts();
    progress?.call(.1);
    final imgs = await _images(products.map((p) => p.thumbUrl));
    progress?.call(.7);
    final doc = pw.Document(theme: _theme, title: '$shop – $title', author: shop);
    final today = dateOnly(DateTime.now(), 'en');

    pw.Widget card(Product p) {
      final img = imgs[p.thumbUrl];
      final price = switch (mode) { 'price' => inr(p.price), 'margin' => inr(marginPrice(p.price, marginPct)), _ => null };
      return pw.Container(
        padding: const pw.EdgeInsets.all(6),
        decoration: pw.BoxDecoration(color: PdfColors.white, border: pw.Border.all(color: _line, width: .6), borderRadius: pw.BorderRadius.circular(5)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Container(
            height: 96,
            alignment: pw.Alignment.center,
            decoration: pw.BoxDecoration(color: _tile, borderRadius: pw.BorderRadius.circular(4)),
            padding: const pw.EdgeInsets.all(4),
            child: img == null ? pw.SizedBox() : pw.Image(img, fit: pw.BoxFit.contain),
          ),
          pw.SizedBox(height: 5),
          pw.SizedBox(
            height: 22,
            child: pw.Text(p.name('en').toUpperCase(), maxLines: 2, style: const pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold)),
          ),
          pw.SizedBox(height: 3),
          pw.Row(children: [
            _code(p.code),
            pw.Spacer(),
            if (p.pcsPerCtn != null) pw.Text('Pcs/CTN ${p.pcsPerCtn}', style: const pw.TextStyle(fontSize: 7, color: _muted)),
          ]),
          if (price != null) ...[
            pw.SizedBox(height: 4),
            pw.Text(price, style: const pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: _accent)),
          ],
        ]),
      );
    }

    const perRow = 4;
    final rows = <pw.Widget>[];
    for (var i = 0; i < products.length; i += perRow) {
      final chunk = products.skip(i).take(perRow).toList();
      rows.add(pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          for (var k = 0; k < perRow; k++) ...[
            pw.Expanded(child: k < chunk.length ? card(chunk[k]) : pw.SizedBox()),
            if (k < perRow - 1) pw.SizedBox(width: 8),
          ],
        ]),
      ));
    }

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(22, 22, 22, 18),
      header: (ctx) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 10), child: _brandBar(shop, title, today)),
      footer: (ctx) => _footer(ctx, footer),
      build: (_) => rows,
    ));
    final bytes = await doc.save();
    progress?.call(1);
    return bytes;
  }

  static pw.Widget _kv(String k, String v) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(width: 70, child: pw.Text(k, style: const pw.TextStyle(fontSize: 8.5, color: _muted))),
          pw.Expanded(child: pw.Text(v, style: const pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold))),
        ]),
      );

  static pw.Widget _table(List<String> head, List<List<String>> rows, List<double> flex, {Set<int> right = const {}}) {
    pw.Widget cell(String t, int i, {bool h = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          child: pw.Text(t,
              textAlign: right.contains(i) ? pw.TextAlign.right : pw.TextAlign.left,
              style: pw.TextStyle(fontSize: 8.5, fontWeight: h ? pw.FontWeight.bold : null, color: h ? _cream : _ink)),
        );
    return pw.Table(
      border: pw.TableBorder.all(color: _line, width: .5),
      columnWidths: {for (var i = 0; i < flex.length; i++) i: pw.FlexColumnWidth(flex[i])},
      children: [
        pw.TableRow(decoration: const pw.BoxDecoration(color: _ink), children: [for (var i = 0; i < head.length; i++) cell(head[i], i, h: true)]),
        for (var r = 0; r < rows.length; r++)
          pw.TableRow(
            decoration: pw.BoxDecoration(color: r.isOdd ? const PdfColor.fromInt(0xFFF6EFE2) : PdfColors.white),
            children: [for (var i = 0; i < rows[r].length; i++) cell(rows[r][i], i)],
          ),
      ],
    );
  }

  /// Booking document (customer copy): items, quantities, prices, totals, instructions.
  static Future<Uint8List> booking(Booking b, {required String shop, required String address}) async {
    await _fonts();
    final doc = pw.Document(theme: _theme, title: 'Booking ${b.no}');
    final cu = b.customer;
    final items = b.items;
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      header: (_) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 12), child: _brandBar(shop, 'Booking #${b.no}', b.status.toUpperCase())),
      footer: (ctx) => _footer(ctx, address),
      build: (_) => [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(children: [
              _kv('Customer', b.customerLine),
              if ((cu['phone'] as String?)?.isNotEmpty ?? false) _kv('Phone', cu['phone'] as String),
              if ((cu['address'] as String?)?.isNotEmpty ?? false) _kv('Address', '${cu['address']} ${cu['city'] ?? ''}'),
              if ((cu['gstin'] as String?)?.isNotEmpty ?? false) _kv('GSTIN', cu['gstin'] as String),
            ]),
          ),
          pw.SizedBox(width: 20),
          pw.Expanded(
            child: pw.Column(children: [
              _kv('Booking ID', '#${b.no}'),
              _kv('Placed at', dateTime(b.placedAt, 'en')),
              _kv('Status', b.status.toUpperCase()),
            ]),
          ),
        ]),
        if ((b.cartNote ?? '').isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(6),
            color: const PdfColor.fromInt(0xFFFFE9A8),
            child: pw.Text('Remarks: ${b.cartNote}', style: const pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
          ),
        ],
        pw.SizedBox(height: 12),
        _table(
          ['#', 'Code', 'Product', 'Qty', 'Disp.', 'Rate', 'Amount'],
          [
            for (var i = 0; i < items.length; i++)
              [
                '${i + 1}',
                '${items[i]['code']}',
                '${items[i]['name']}${(items[i]['item_note'] as String?)?.isNotEmpty == true ? '\nNote: ${items[i]['item_note']}' : ''}',
                '${items[i]['qty']}',
                '${items[i]['qty_dispatched'] ?? 0}',
                inr(numOf(items[i]['unit_price'])),
                inr(numOf(items[i]['line_total'])),
              ],
          ],
          [.5, 1.1, 4, .8, .8, 1.3, 1.5],
          right: {3, 4, 5, 6},
        ),
        pw.SizedBox(height: 10),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 220,
            child: pw.Column(children: [
              _kv('Subtotal', inr(b.subtotal)),
              if (b.couponDiscount > 0) _kv('Coupon ${b.couponCode ?? ''}', '- ${inr(b.couponDiscount)}'),
              if (b.extraDiscount > 0) _kv('Discount', '- ${inr(b.extraDiscount)}'),
              pw.Divider(color: _line),
              pw.Row(children: [
                pw.Expanded(child: pw.Text('TOTAL', style: pw.TextStyle(font: _head, fontSize: 14))),
                pw.Text(inr(b.total), style: const pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _accent)),
              ]),
            ]),
          ),
        ),
        pw.SizedBox(height: 24),
        pw.Center(child: pw.Text('Thank you for working with us', style: const pw.TextStyle(fontSize: 9, color: _muted))),
      ],
    ));
    return doc.save();
  }

  /// Challan copy built from the challan row, used when the admin has not uploaded a PDF.
  static Future<Uint8List> challan(Map<String, dynamic> ch, Booking b, {required String shop, required String address, String gstin = ''}) async {
    await _fonts();
    final doc = pw.Document(theme: _theme, title: 'Challan ${ch['challan_no']}');
    final items = ((ch['items'] as List?) ?? const []).cast<Map>();
    final cancelled = ch['is_cancelled'] == true;
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      header: (_) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: _brandBar(shop, 'Delivery challan${gstin.isEmpty ? '' : ' · GSTIN $gstin'}', '${ch['challan_no']}')),
      footer: (ctx) => _footer(ctx, address),
      build: (_) => [
        if (cancelled)
          pw.Center(
            child: pw.Transform.rotate(
              angle: -.2,
              child: pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.red, width: 2)),
                child: pw.Text('CANCELLED', style: pw.TextStyle(font: _head, fontSize: 26, color: PdfColors.red)),
              ),
            ),
          ),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Column(children: [_kv('To', b.customerLine), _kv('Booking', '#${b.no}')])),
          pw.SizedBox(width: 20),
          pw.Expanded(
            child: pw.Column(children: [
              _kv('Challan no.', '${ch['challan_no']}'),
              _kv('Date', dateOnly(parseDate(ch['date']) ?? DateTime.now(), 'en')),
              if (ch['transport'] != null) _kv('Transport', '${ch['transport']}'),
              if (ch['vehicle_no'] != null) _kv('Vehicle no.', '${ch['vehicle_no']}'),
              if (ch['lr_no'] != null) _kv('LR no.', '${ch['lr_no']}'),
            ]),
          ),
        ]),
        pw.SizedBox(height: 12),
        _table(
          ['#', 'Code', 'Product', 'Qty', 'Rate', 'Amount'],
          [
            for (var i = 0; i < items.length; i++)
              ['${i + 1}', '${items[i]['code']}', '${items[i]['name']}', '${items[i]['qty']}', inr(numOf(items[i]['rate'])), inr(numOf(items[i]['amount']))],
          ],
          [.5, 1.1, 4.2, .8, 1.3, 1.5],
          right: {3, 4, 5},
        ),
        pw.SizedBox(height: 10),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 220,
            child: pw.Column(children: [
              _kv('Total qty', '${ch['total_qty']}'),
              _kv('Amount', inr(numOf(ch['total_amount']))),
              if (numOf(ch['discount_amt']) > 0) _kv('Discount', '- ${inr(numOf(ch['discount_amt']))}'),
              pw.Divider(color: _line),
              _kv('Net amount', inr(numOf(ch['net_amount']))),
            ]),
          ),
        ),
        pw.SizedBox(height: 40),
        pw.Row(children: [
          pw.Expanded(child: pw.Text('Receiver signature', style: const pw.TextStyle(fontSize: 9, color: _muted))),
          pw.Text('For ${shop.toUpperCase()}', style: const pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
        ]),
      ],
    ));
    return doc.save();
  }
}
