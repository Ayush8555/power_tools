import '../env.dart';

/// Storage paths in the DB (e.g. "seed/drill.png", "products/x.webp") become public URLs.
String? mediaUrl(String? path, {String bucket = 'media'}) {
  if (path == null || path.isEmpty) return null;
  if (path.startsWith('http')) return path;
  return '${Env.supabaseUrl}/storage/v1/object/public/$bucket/$path';
}
