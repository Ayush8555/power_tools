import 'package:intl/intl.dart';

/// Money with Indian grouping and Latin digits in every language: ₹1,23,456 or ₹1,487.50.
String inr(num? v) {
  final n = (v ?? 0).toDouble();
  final whole = n == n.roundToDouble();
  final f = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: whole ? 0 : 2);
  return f.format(n);
}

/// "₹ 1,487" — the spaced form used on product cards (PRD 6.11).
String inrSpaced(num? v) => inr(v).replaceFirst('₹', '₹ ');

/// 16 Dec 2026, 12:59 PM in English/Hinglish; month names localised for Hindi/Telugu. Digits stay 0-9.
String dateTime(DateTime d, String localeTag) {
  final loc = (localeTag == 'hi' || localeTag == 'te') ? localeTag : 'en';
  final local = d.toLocal();
  return '${DateFormat('d MMM y', loc).format(local)}, ${DateFormat('hh:mm a', 'en').format(local)}';
}

String dateOnly(DateTime d, String localeTag) {
  final loc = (localeTag == 'hi' || localeTag == 'te') ? localeTag : 'en';
  return DateFormat('d MMM y', loc).format(d.toLocal());
}

DateTime? parseDate(dynamic v) => v == null ? null : DateTime.tryParse(v.toString());
num numOf(dynamic v) => v is num ? v : num.tryParse('${v ?? 0}') ?? 0;
