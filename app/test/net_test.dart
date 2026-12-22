import 'dart:async';

import 'package:ameen_app/core/data/net.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// A server whose answer arrives in parts, with pauses we choose.
class _Slow extends http.BaseClient {
  _Slow(this.parts, {this.headerDelay = Duration.zero});
  final List<(Duration, String)> parts;
  final Duration headerDelay;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    await Future.delayed(headerDelay);
    Stream<List<int>> body() async* {
      for (final (d, s) in parts) {
        await Future.delayed(d);
        yield s.codeUnits;
      }
    }
    return http.StreamedResponse(body(), 200);
  }
}

void main() {
  const w = Duration(milliseconds: 200);
  Future<String> get(http.BaseClient inner) async {
    final c = TimeLimitClient(wait: w, inner: inner);
    return (await c.get(Uri.parse('https://x/rest/v1/a'))).body;
  }

  test('a slow line that keeps sending is never cut', () async {
    final parts = [for (var i = 0; i < 6; i++) (const Duration(milliseconds: 120), 'p$i')];
    expect(await get(_Slow(parts)), 'p0p1p2p3p4p5'); // 720 ms in all, never 200 ms without bytes
  });

  test('no answer at all fails as a slow line', () async {
    lastSlowLine = null;
    await expectLater(get(_Slow([], headerDelay: const Duration(seconds: 1))), throwsA(isA<TimeoutException>()));
    expect(lineWasSlow, isTrue);
  });

  test('an answer that stops half way fails, and its late bytes do no harm', () async {
    final errors = <Object>[];
    await runZonedGuarded(() async {
      await expectLater(
          get(_Slow([(Duration.zero, 'a'), (const Duration(milliseconds: 600), 'b')])), throwsA(isA<TimeoutException>()));
      await Future.delayed(const Duration(milliseconds: 800)); // the late part arrives after the failure
    }, (e, _) => errors.add(e));
    expect(errors, isEmpty);
  });
}
