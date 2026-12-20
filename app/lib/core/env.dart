/// Build-time settings: pass with --dart-define-from-file=env.json (see app/README.md).
abstract final class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const sentryDsn = String.fromEnvironment('SENTRY_DSN');
  static const brand = String.fromEnvironment('BRAND', defaultValue: 'Madina Power Tools');
  static const storeUrl = String.fromEnvironment('STORE_URL', defaultValue: 'https://play.google.com/store/apps/details?id=in.madinapowertools.app');
  static const webUrl = String.fromEnvironment('WEB_URL', defaultValue: '');
  static bool get configured => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
