import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart';
import '../data/models.dart';

/// Opened in main() before runApp.
late Box prefs;

final apiProvider = Provider<Api>((ref) => Api(Supabase.instance.client));

// ---------------------------------------------------------------- language
/// App languages: en, hi, te, hi_Latn (Hinglish).
const appLocales = [Locale('en'), Locale('hi'), Locale('te'), Locale.fromSubtags(languageCode: 'hi', scriptCode: 'Latn')];

String localeTag(Locale l) => l.scriptCode == 'Latn' ? 'hi_Latn' : l.languageCode;
Locale localeFromTag(String t) => t == 'hi_Latn' || t == 'hi-Latn'
    ? const Locale.fromSubtags(languageCode: 'hi', scriptCode: 'Latn')
    : Locale(['en', 'hi', 'te'].contains(t) ? t : 'en');

class LocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() {
    final saved = prefs.get('locale') as String?;
    if (saved != null) return localeFromTag(saved);
    // First launch: phone language if Hindi or Telugu, else English.
    final device = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    return Locale(device == 'hi' || device == 'te' ? device : 'en');
  }

  Future<void> set(Locale l) async {
    state = l;
    await prefs.put('locale', localeTag(l));
    // also saved on the profile so pushes and emails come in this language
    if (Supabase.instance.client.auth.currentSession != null) {
      unawaited(ref.read(apiProvider).updateSettings(language: Api.serverLang(localeTag(l))).catchError((_) {}));
    }
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale>(LocaleNotifier.new);
final langProvider = Provider<String>((ref) => localeTag(ref.watch(localeProvider)));

// ---------------------------------------------------------------- theme
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.values.byName(prefs.get('theme', defaultValue: 'system') as String);
  Future<void> set(ThemeMode m) async {
    state = m;
    await prefs.put('theme', m.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

// ---------------------------------------------------------------- connectivity
final onlineProvider = StreamProvider<bool>((ref) async* {
  final c = Connectivity();
  bool on(List<ConnectivityResult> r) => r.any((x) => x != ConnectivityResult.none);
  yield on(await c.checkConnectivity());
  yield* c.onConnectivityChanged.map(on);
});

// ---------------------------------------------------------------- session & profile
final authProvider = StreamProvider<AuthState>((ref) => Supabase.instance.client.auth.onAuthStateChange);

class ProfileNotifier extends AsyncNotifier<Profile?> {
  @override
  Future<Profile?> build() async {
    ref.watch(authProvider);
    if (Supabase.instance.client.auth.currentSession == null) return null;
    final uid = Supabase.instance.client.auth.currentUser?.id;
    final raw = prefs.get('profile') as String?;
    // Only this login's own saved profile (another account may have used the phone before).
    final cached = raw != null && uid != null && prefs.get('profile_uid') == uid
        ? Profile(Map<String, dynamic>.from(jsonDecode(raw) as Map))
        : null;
    if (cached != null && !state.hasValue) {
      // Open at once with the last known profile; the fresh one replaces it when it arrives (slow line or offline).
      Future.microtask(_refreshQuietly);
      return cached;
    }
    try {
      return await _fetch(uid);
    } catch (_) {
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<Profile?> _fetch(String? uid) async {
    final p = await ref.read(apiProvider).profile();
    if (p != null) {
      await prefs.put('profile', jsonEncode(p.j));
      await prefs.put('profile_uid', uid);
      _syncLanguage(p);
    }
    return p;
  }

  Future<void> _refreshQuietly() async {
    try {
      state = AsyncData(await _fetch(Supabase.instance.client.auth.currentUser?.id));
    } catch (_) {/* stay on the saved profile */}
  }

  Future<void> refresh() async {
    state = AsyncData(await ref.read(apiProvider).profile());
  }

  void set(Profile? p) => state = AsyncData(p);

  /// The app and the account speak one language. A language picked on this phone wins and is saved to the account
  /// (pushes and emails use it); with no choice made here, the account's saved language is used.
  void _syncLanguage(Profile p) {
    final picked = prefs.get('locale') as String?;
    if (picked == null) {
      if (p.language != 'en') unawaited(ref.read(localeProvider.notifier).set(localeFromTag(p.language)));
    } else if (Api.serverLang(picked) != p.language) {
      unawaited(ref.read(apiProvider).updateSettings(language: Api.serverLang(picked)).catchError((_) {}));
    }
  }
}

final profileProvider = AsyncNotifierProvider<ProfileNotifier, Profile?>(ProfileNotifier.new);

// ---------------------------------------------------------------- home feed (cached, refreshed in background)
class HomeNotifier extends AsyncNotifier<HomeFeed> {
  bool reminderShown = false;

  @override
  Future<HomeFeed> build() async {
    final lang = ref.watch(langProvider);
    final cached = prefs.get('home_$lang') as String?;
    if (cached != null && !state.hasValue) {
      // show the cache at once, refresh behind it
      Future.microtask(_refresh);
      return HomeFeed(Map<String, dynamic>.from(jsonDecode(cached) as Map));
    }
    return _load(lang);
  }

  Future<HomeFeed> _load(String lang) async {
    final f = await ref.read(apiProvider).homeFeed(lang, withReminder: !reminderShown);
    final copy = Map<String, dynamic>.from(f.j)..remove('reminder');
    await prefs.put('home_$lang', jsonEncode(copy));
    ref.read(cartCountProvider.notifier).set(f.cartCount);
    ref.read(unreadProvider.notifier).set(f.unread);
    return f;
  }

  Future<void> _refresh() async {
    try {
      state = AsyncData(await _load(ref.read(langProvider)));
    } catch (_) {/* stay on cache */}
  }

  Future<void> refresh() => _refresh();
}

final homeProvider = AsyncNotifierProvider<HomeNotifier, HomeFeed>(HomeNotifier.new);

// ---------------------------------------------------------------- counters
class CountNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void set(int v) => state = v;
}

final cartCountProvider = NotifierProvider<CountNotifier, int>(CountNotifier.new);

/// Goes up each time the cart came back from the server, so totals are asked for only once the server has the
/// change (not for the instant on-screen change before it is saved).
final cartSavedProvider = NotifierProvider<CountNotifier, int>(CountNotifier.new);
final unreadProvider = NotifierProvider<CountNotifier, int>(CountNotifier.new);

// ---------------------------------------------------------------- cart
class CartNotifier extends AsyncNotifier<List<CartLine>> {
  @override
  Future<List<CartLine>> build() async {
    ref.watch(authProvider);
    final lines = await ref.read(apiProvider).cart();
    ref.read(cartCountProvider.notifier).set(lines.length);
    ref.read(cartSavedProvider.notifier).set(ref.read(cartSavedProvider) + 1);
    return lines;
  }

  int qtyOf(String productId) =>
      state.value?.firstWhere((l) => l.productId == productId, orElse: () => CartLine({'product_id': '', 'qty': 0})).qty ?? 0;

  /// Changes the screen at once (quantity, removal, badge), then saves; on failure the old cart comes back.
  /// The full cart (prices, totals) reloads behind it, so a tap costs one trip to the server, not two.
  Future<void> setQty(String productId, int qty, {String? note}) async {
    final before = state;
    final countBefore = ref.read(cartCountProvider);
    final lines = state.value;
    if (lines != null) {
      final has = lines.any((l) => l.productId == productId);
      if (has) {
        state = AsyncData([
          for (final l in lines)
            if (l.productId != productId)
              l
            else if (qty > 0)
              CartLine({...l.j, 'qty': qty, 'line_total': l.price * qty, 'item_note': ?note}),
        ]);
        if (qty <= 0) ref.read(cartCountProvider.notifier).set(lines.length - 1);
      } else if (qty > 0) {
        ref.read(cartCountProvider.notifier).set(lines.length + 1);
      }
    }
    final int n;
    try {
      n = await ref.read(apiProvider).cartSet(productId, qty, note: note);
    } catch (_) {
      state = before;
      ref.read(cartCountProvider.notifier).set(countBefore);
      rethrow;
    }
    ref.read(cartCountProvider.notifier).set(n);
    unawaited(reload().catchError((_) {}));
  }

  Future<void> reload() async {
    state = AsyncData(await ref.read(apiProvider).cart());
    ref.read(cartSavedProvider.notifier).set(ref.read(cartSavedProvider) + 1);
  }
}

final cartProvider = AsyncNotifierProvider<CartNotifier, List<CartLine>>(CartNotifier.new);

// ---------------------------------------------------------------- "Notify me" alerts
/// Open stock alerts of the signed-in customer, so every list shows "Notify me" as set (not only the product page).
class StockAlertsNotifier extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    ref.watch(authProvider);
    try {
      return await ref.read(apiProvider).myStockAlerts();
    } catch (_) {
      return <String>{};
    }
  }

  void added(String productId) => state = AsyncData({...?state.value, productId});
}

final stockAlertsProvider = AsyncNotifierProvider<StockAlertsNotifier, Set<String>>(StockAlertsNotifier.new);

// ---------------------------------------------------------------- recent searches
class RecentSearches extends Notifier<List<String>> {
  @override
  List<String> build() => (prefs.get('recent', defaultValue: <String>[]) as List).cast<String>();
  void add(String q) {
    final t = q.trim();
    if (t.length < 2) return;
    state = [t, ...state.where((e) => e.toLowerCase() != t.toLowerCase())].take(8).toList();
    prefs.put('recent', state);
  }

  void clear() {
    state = [];
    prefs.put('recent', state);
  }
}

final recentSearchesProvider = NotifierProvider<RecentSearches, List<String>>(RecentSearches.new);
