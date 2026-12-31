import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/auth_screens.dart';
import '../features/auth/splash.dart';
import '../features/bookings/bookings.dart';
import '../features/cart/cart.dart';
import '../features/home/home.dart';
import '../features/misc/misc_screens.dart';
import '../features/notifications/notifications.dart';
import '../features/products/catalogue.dart';
import '../features/products/categories.dart';
import '../features/products/product_detail.dart';
import '../features/products/search.dart';
import '../features/profile/profile.dart';
import 'state/providers.dart';
import 'widgets/shell.dart';

/// Becomes true when the splash animation has played once.
class SplashDone extends Notifier<bool> {
  @override
  bool build() => false;
  void done() => state = true;
}

final splashDoneProvider = NotifierProvider<SplashDone, bool>(SplashDone.new);

/// Force update / maintenance, from public settings (PRD 6.20). The last known answer opens the app at once; the
/// server's fresh answer follows and moves the app to the update or maintenance screen if that changed. With no
/// saved answer (first open) the splash waits up to 6 s, so a slow line never keeps the app closed.
final gateProvider = StreamProvider<String?>((ref) async* {
  final info = await PackageInfo.fromPlatform();
  String? decide(Map s) {
    final msg = (s['maintenance_message'] as String?)?.trim() ?? '';
    if (msg.isNotEmpty) return 'maintenance';
    final min = (s['min_app_version'] as String?) ?? '0.0.0';
    // the web version is always the newest build, so "update the app" applies to phones only
    return !kIsWeb && _older(info.version, min) ? 'update' : null;
  }

  final saved = prefs.get('gate') as String?;
  if (saved != null) yield decide(jsonDecode(saved) as Map);
  try {
    final s = await ref.read(apiProvider).publicSettings().timeout(Duration(seconds: saved != null ? 15 : 6));
    final keep = {'maintenance_message': s['maintenance_message'], 'min_app_version': s['min_app_version']};
    await prefs.put('gate', jsonEncode(keep));
    yield decide(keep);
  } catch (_) {
    if (saved == null) yield null; // offline or slow on the first open: let the app open
  }
});

bool _older(String have, String need) {
  List<int> p(String v) => v.split('.').map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0).toList();
  final a = p(have), b = p(need);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x < y;
  }
  return false;
}

const _public = {'/signin', '/signup', '/otp', '/forgot', '/page'};

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authProvider, (_, _) => refresh.value++);
  ref.listen(profileProvider, (_, _) => refresh.value++);
  ref.listen(splashDoneProvider, (_, _) => refresh.value++);
  ref.listen(gateProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);
  // A page asked for before the app was ready (a link opened in the browser, like /product/123): opened once the
  // splash, sign-in and profile are done, instead of Home.
  String? wanted;
  String toSplash(GoRouterState state) {
    final loc = state.matchedLocation;
    if (loc != '/splash' && !_public.any((p) => loc == p || loc.startsWith('$p/'))) wanted ??= state.uri.toString();
    return '/splash';
  }

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final isPublic = _public.any((p) => loc == p || loc.startsWith('$p/'));
      if (!ref.read(splashDoneProvider)) return loc == '/splash' ? null : toSplash(state);

      final gate = ref.read(gateProvider);
      if (gate.isLoading) return loc == '/splash' ? null : toSplash(state);
      if (gate.value == 'update') return loc == '/update' ? null : '/update';
      if (gate.value == 'maintenance') return loc == '/maintenance' ? null : '/maintenance';

      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) return isPublic ? null : '/signin';
      // OTP / password reset screens keep control until they finish.
      if (loc == '/otp' || loc == '/forgot') return null;

      final prof = ref.read(profileProvider);
      if (prof.isLoading && !prof.hasValue) return loc == '/splash' ? null : toSplash(state);
      final p = prof.value;
      if (p == null) return isPublic ? null : '/signin';
      // an account still waiting (or refused) can read the policies and delete itself (Play account-deletion rule)
      if (!p.isActive) return loc == '/waiting' || loc.startsWith('/page') || loc == '/profile/delete' ? null : '/waiting';
      if (loc == '/splash' || loc == '/waiting' || (isPublic && !loc.startsWith('/page'))) {
        final w = wanted;
        wanted = null;
        // the web version has no push notifications, so it never asks
        return w ?? (kIsWeb || prefs.get('asked_push') == true ? '/home' : '/allow-notifications');
      }
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/signin', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/signup', builder: (_, _) => const SignUpScreen()),
      GoRoute(path: '/otp', builder: (_, s) => OtpScreen(email: s.uri.queryParameters['email'] ?? '')),
      GoRoute(path: '/forgot', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: '/waiting', builder: (_, _) => const WaitingScreen()),
      GoRoute(path: '/allow-notifications', builder: (_, _) => const NotificationPermissionScreen()),
      GoRoute(path: '/update', builder: (_, _) => const ForceUpdateScreen()),
      GoRoute(path: '/maintenance', builder: (_, _) => const MaintenanceScreen()),
      GoRoute(path: '/page/:key', builder: (_, s) => PolicyPage(keyName: s.pathParameters['key']!)),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/products', builder: (_, _) => const CategoriesScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/bookings', builder: (_, _) => const BookingsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/cart', builder: (_, _) => const CartScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/pending', builder: (_, _) => const PendingScreen())]),
        ],
      ),
      GoRoute(
          path: '/category/:id',
          builder: (_, s) => CategoryProductsScreen(categoryId: s.pathParameters['id']!, subId: s.uri.queryParameters['sub'])),
      GoRoute(path: '/product/:id', builder: (_, s) => ProductDetailScreen(id: s.pathParameters['id']!)),
      GoRoute(
          path: '/product/:id/spares',
          builder: (_, s) => SparesScreen(machineId: s.pathParameters['id']!, title: s.extra as String?)),
      GoRoute(path: '/search', builder: (_, s) => SearchScreen(initial: s.uri.queryParameters['q'])),
      GoRoute(path: '/scan', builder: (_, _) => const ScanScreen()),
      GoRoute(
          path: '/section/:key',
          builder: (_, s) => SectionScreen(sectionKey: s.pathParameters['key']!, title: s.uri.queryParameters['title'] ?? '')),
      GoRoute(
          path: '/catalogue',
          builder: (_, s) => CatalogueViewer(url: s.uri.queryParameters['url']!, title: s.uri.queryParameters['title'] ?? '')),
      GoRoute(path: '/booking/:id', builder: (_, s) => BookingDetailScreen(id: s.pathParameters['id']!)),
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
      GoRoute(path: '/profile/edit', builder: (_, _) => const EditProfileScreen()),
      GoRoute(path: '/profile/password', builder: (_, _) => const ChangePasswordScreen()),
      GoRoute(path: '/profile/notifications', builder: (_, _) => const NotificationSettingsScreen()),
      GoRoute(path: '/profile/users', builder: (_, _) => const StaffScreen()),
      GoRoute(path: '/profile/wholesale', builder: (_, _) => const ApplyWholesaleScreen()),
      GoRoute(path: '/profile/delete', builder: (_, _) => const DeleteAccountScreen()),
      GoRoute(path: '/support', builder: (_, _) => const SupportScreen()),
    ],
  );
});
