import 'dart:async';

import 'package:http/http.dart' as http;

/// When a call last failed because the line was too slow (shown as "Internet is slow" on Retry screens).
DateTime? lastSlowLine;

bool get lineWasSlow => lastSlowLine != null && DateTime.now().difference(lastSlowLine!) < const Duration(seconds: 30);

/// HTTP client for every server call. On a slow or stalled mobile line a call must end with a clear message instead
/// of spinning for ever: no answer within 15 s, or a 15 s pause while the answer is arriving, fails the call with
/// "Internet is slow, try again". A slow line that keeps sending is left to finish. Files (photo uploads, documents)
/// and server functions are left alone: they are bigger and may need longer on a slow line.
class TimeLimitClient extends http.BaseClient {
  TimeLimitClient({this.wait = const Duration(seconds: 15), http.Client? inner}) : _inner = inner ?? http.Client();
  final Duration wait;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final p = request.url.path;
    if (p.contains('/storage/') || p.contains('/functions/')) return _inner.send(request);
    try {
      final r = await _inner.send(request).timeout(wait);
      return http.StreamedResponse(
        _stallLimit(r.stream),
        r.statusCode,
        contentLength: r.contentLength,
        request: r.request,
        headers: r.headers,
        isRedirect: r.isRedirect,
        persistentConnection: r.persistentConnection,
        reasonPhrase: r.reasonPhrase,
      );
    } on TimeoutException {
      lastSlowLine = DateTime.now();
      rethrow;
    }
  }

  /// The answer's bytes, failing with TimeoutException after [wait] without new bytes. The rest of a stalled answer
  /// is dropped (late bytes must not reach a closed stream).
  Stream<List<int>> _stallLimit(Stream<List<int>> body) {
    late final StreamController<List<int>> out;
    StreamSubscription<List<int>>? sub;
    Timer? timer;
    void arm() {
      timer?.cancel();
      timer = Timer(wait, () {
        lastSlowLine = DateTime.now();
        sub?.cancel();
        if (!out.isClosed) {
          out.addError(TimeoutException('slow line', wait));
          out.close();
        }
      });
    }

    out = StreamController<List<int>>(
      onListen: () {
        arm();
        sub = body.listen(
          (d) {
            if (out.isClosed) return;
            arm();
            out.add(d);
          },
          onError: (Object e, StackTrace st) {
            if (!out.isClosed) out.addError(e, st);
          },
          onDone: () {
            timer?.cancel();
            if (!out.isClosed) out.close();
          },
          cancelOnError: true,
        );
      },
      onCancel: () {
        timer?.cancel();
        return sub?.cancel();
      },
    );
    return out.stream;
  }

  @override
  void close() => _inner.close();
}
