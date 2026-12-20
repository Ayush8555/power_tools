// Every string exists in all four languages with the same placeholders (PRD 10).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> arb(String l) => jsonDecode(File('lib/l10n/app_$l.arb').readAsStringSync()) as Map<String, dynamic>;
  final en = arb('en');
  Set<String> keys(Map<String, dynamic> m) => m.keys.where((k) => !k.startsWith('@')).toSet();
  Set<String> holes(String v) => RegExp(r'\{(\w+)').allMatches(v).map((m) => m.group(1)!).toSet();

  for (final l in ['hi', 'te', 'hi_Latn']) {
    test('$l has every key and placeholder', () {
      final m = arb(l);
      expect(keys(m).difference(keys(en)), isEmpty, reason: 'extra keys in $l');
      expect(keys(en).difference(keys(m)), isEmpty, reason: 'missing keys in $l');
      for (final k in keys(en)) {
        expect(holes(m[k] as String), holes(en[k] as String), reason: '$l.$k placeholders');
        expect((m[k] as String).trim(), isNotEmpty, reason: '$l.$k empty');
      }
    });
  }
}
