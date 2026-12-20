import 'package:flutter/widgets.dart' show ImageProvider;

import '../env.dart';

/// Screen previews (test/preview_test.dart) point images at local files. Null in the app.
ImageProvider? Function(String path)? localMedia;

/// Storage paths in the DB (e.g. "seed/drill.png", "products/x.webp") become public URLs.
String? mediaUrl(String? path, {String bucket = 'media'}) {
  if (path == null || path.isEmpty) return null;
  if (path.startsWith('http')) return path;
  return '${Env.supabaseUrl}/storage/v1/object/public/$bucket/$path';
}
