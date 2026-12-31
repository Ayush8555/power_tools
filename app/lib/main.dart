import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/cupertino.dart' show CupertinoLocalizations;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/data/net.dart';
import 'core/env.dart';
import 'core/router.dart';
import 'core/services/push.dart';
import 'core/state/providers.dart';
import 'core/theme/screen_fit.dart';
import 'core/theme/theme.dart';
import 'core/theme/tokens.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // web: addresses like /product/123 instead of /#/product/123 (the host sends every path to index.html)
  usePathUrlStrategy();
  // and the address bar follows every page opened with push (a product, a booking), so it can be shared or reloaded
  GoRouter.optionURLReflectsImperativeAPIs = true;
  if (!Env.configured) {
    throw StateError('SUPABASE_URL / SUPABASE_ANON_KEY missing. Build with --dart-define-from-file=env.json (see app/README.md).');
  }
  await Hive.initFlutter();
  prefs = await Hive.openBox('prefs');
  await initializeDateFormatting();
  await Supabase.initialize(
    url: Env.supabaseUrl,
    anonKey: Env.supabaseAnonKey,
    httpClient: TimeLimitClient(),
    // a failed read is tried once more (a short drop); more tries would keep a stalled line spinning for a minute
    postgrestOptions: const PostgrestClientOptions(retryCount: 1),
  );
  if (!kIsWeb) {
    try {
      await Firebase.initializeApp();
      await Push.init();
    } catch (_) {/* Firebase not configured in this build: app still works without push */}
  }
  // phones stay upright; tablets turn freely (Android 16 lets them anyway), the layout follows
  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  if (view == null || view.physicalSize.shortestSide / view.devicePixelRatio < 600) {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }

  Future<void> run() async => runApp(const ProviderScope(child: MadinaApp()));
  if (Env.sentryDsn.isEmpty) {
    await run();
  } else {
    await SentryFlutter.init((o) {
      o.dsn = Env.sentryDsn;
      o.tracesSampleRate = 0.1;
      o.sendDefaultPii = false;
    }, appRunner: run);
  }
}

class MadinaApp extends ConsumerWidget {
  const MadinaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final mode = ref.watch(themeModeProvider);
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: Env.brand,
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      scrollBehavior: const _AppScroll(),
      locale: locale,
      supportedLocales: appLocales,
      localizationsDelegates: const [
        S.delegate,
        _LatinMaterial(),
        _LatinCupertino(),
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      themeMode: mode,
      theme: buildTheme(AppColors.light, Brightness.light, locale),
      darkTheme: buildTheme(AppColors.dark, Brightness.dark, locale),
      builder: (context, child) => ScreenFit(child: child!),
    );
  }
}

/// Lists and sliders can also be dragged with a laptop's mouse (Flutter allows only touch by default).
class _AppScroll extends MaterialScrollBehavior {
  const _AppScroll();
  @override
  Set<PointerDeviceKind> get dragDevices =>
      {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus, PointerDeviceKind.invertedStylus};
}

/// Hinglish (hi-Latn): Material's own strings (Back, Cancel, date picker) in English rather than Devanagari.
class _LatinMaterial extends LocalizationsDelegate<MaterialLocalizations> {
  const _LatinMaterial();
  @override
  bool isSupported(Locale l) => l.scriptCode == 'Latn';
  @override
  Future<MaterialLocalizations> load(Locale l) => GlobalMaterialLocalizations.delegate.load(const Locale('en'));
  @override
  bool shouldReload(covariant LocalizationsDelegate old) => false;
}

class _LatinCupertino extends LocalizationsDelegate<CupertinoLocalizations> {
  const _LatinCupertino();
  @override
  bool isSupported(Locale l) => l.scriptCode == 'Latn';
  @override
  Future<CupertinoLocalizations> load(Locale l) => GlobalCupertinoLocalizations.delegate.load(const Locale('en'));
  @override
  bool shouldReload(covariant LocalizationsDelegate old) => false;
}
