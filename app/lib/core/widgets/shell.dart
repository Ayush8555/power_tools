import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../env.dart';
import '../services/push.dart';
import '../state/providers.dart';
import '../theme/theme.dart';
import '../theme/tokens.dart';
import 'basics.dart';
import 'graphics.dart';
import 'motion.dart';

/// The tabs' own scaffold. The side menu lives here, so it opens over the floating bar instead of under it.
final shellScaffoldKey = GlobalKey<ScaffoldState>();

/// Five tabs in a floating bar: Home · Products · Bookings · Cart · Pending.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final cart = ref.watch(cartCountProvider);
    final online = ref.watch(onlineProvider).value ?? true;
    final items = [
      (LucideIcons.house, s.nav_home, 0),
      (LucideIcons.layoutGrid, s.nav_products, 0),
      (LucideIcons.clipboardList, s.nav_bookings, 0),
      (LucideIcons.shoppingCart, s.nav_cart, cart),
      (LucideIcons.clock, s.nav_pending, 0),
    ];
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        key: shellScaffoldKey,
        drawer: const AppDrawer(),
        // swipe from the edge opens the menu on Home only (other tabs scroll sideways)
        drawerEnableOpenDragGesture: shell.currentIndex == 0,
        extendBody: true,
        body: Column(children: [
          if (!online) const OfflineBar(),
          Expanded(child: shell),
        ]),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: _FloatingNav(
            items: items,
            index: shell.currentIndex,
            onTap: (i) {
              HapticFeedback.selectionClick();
              shell.goBranch(i, initialLocation: i == shell.currentIndex);
            },
          ),
        ),
      ),
    );
  }
}

class _FloatingNav extends StatelessWidget {
  const _FloatingNav({required this.items, required this.index, required this.onTap});
  final List<(IconData, String, int)> items;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.nav),
        border: Border.all(color: c.line),
        boxShadow: [BoxShadow(color: const Color(0xFF1B1712).withValues(alpha: .16), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              flex: i == index ? 19 : 10,
              child: Semantics(
                selected: i == index,
                button: true,
                label: items[i].$2,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(i),
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      height: 40,
                      padding: EdgeInsets.symmetric(horizontal: i == index ? 8 : 0),
                      decoration: BoxDecoration(
                        color: i == index ? c.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(Radii.iconBtn + 4),
                      ),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                        if (items[i].$1 == LucideIcons.shoppingCart) CartTarget(child: Badge(
                          isLabelVisible: items[i].$3 > 0,
                          backgroundColor: c.accentStrong,
                          label: Text(items[i].$3 > 99 ? '99+' : '${items[i].$3}'),
                          child: Icon(items[i].$1, size: 20, color: i == index ? c.onPrimary : c.muted),
                        )) else Badge(
                          isLabelVisible: items[i].$3 > 0,
                          backgroundColor: c.accentStrong,
                          label: Text(items[i].$3 > 99 ? '99+' : '${items[i].$3}'),
                          child: Icon(items[i].$1, size: 20, color: i == index ? c.onPrimary : c.muted),
                        ),
                        if (i == index) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(items[i].$2,
                                maxLines: 1,
                                overflow: TextOverflow.fade,
                                softWrap: false,
                                style: context.t.body(size: 12.5, weight: FontWeight.w700, color: c.onPrimary)),
                          ),
                        ],
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class OfflineBar extends StatelessWidget {
  const OfflineBar({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.warning,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
          child: Row(children: [
            const Icon(LucideIcons.wifiOff, size: 16, color: Color(0xFF1B1712)),
            const SizedBox(width: 8),
            Text(context.s.offline, style: context.t.body(size: 13, weight: FontWeight.w600, color: const Color(0xFF1B1712))),
          ]),
        ),
      ),
    );
  }
}

/// Side menu (PRD 6.17): Home, Profile, My Orders, Booking Pending Items, My User List, Support, policies, Logout, Delete.
class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = context.s;
    final p = ref.watch(profileProvider).value;
    final dark = Theme.of(context).brightness == Brightness.dark;
    void go(String path, {bool tab = false}) {
      // take the router before the menu closes: the menu's own context goes away with it
      final router = GoRouter.of(context);
      Navigator.pop(context);
      tab ? router.go(path) : router.push(path);
    }

    Widget item(IconData i, String label, VoidCallback onTap, {Color? color}) => ListTile(
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(Radii.iconBtn)),
            child: Icon(i, size: 19, color: color ?? c.text),
          ),
          title: Text(label, style: context.t.body(size: 15, weight: FontWeight.w600, color: color)),
          trailing: Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
          onTap: onTap,
          minVerticalPadding: 6,
          dense: true,
        );

    return Drawer(
      backgroundColor: c.bg,
      child: Column(children: [
        Container(
          width: double.infinity,
          color: c.primary,
          child: Stack(children: [
           ToolPattern(color: c.onPrimary, opacity: .07),
           Padding(
          padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 20, 20, 20),
          child: Row(children: [
            Avatar(initials: p?.initials ?? '?', size: 52, inverse: true),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p?.displayName ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: context.t.body(size: 16, weight: FontWeight.w700, color: c.onPrimary)),
                const SizedBox(height: 2),
                Text(p?.isWholesale == true ? s.wholesale : s.retail,
                    style: context.t.body(size: 12.5, color: c.onPrimary.withValues(alpha: .75))),
                if (p?.customerCode != null)
                  Text('${s.customer_code}: ${p!.customerCode}',
                      style: context.t.body(size: 12.5, color: c.onPrimary.withValues(alpha: .75))),
              ]),
            ),
          ]),
           ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
            item(LucideIcons.house, s.nav_home, () => go('/home', tab: true)),
            item(LucideIcons.user, s.profile, () => go('/profile')),
            item(LucideIcons.clipboardList, s.my_orders, () => go('/bookings', tab: true)),
            item(LucideIcons.clock, s.booking_pending_items, () => go('/pending', tab: true)),
            if (p?.isWholesale == true && p?.isOwner == true) item(LucideIcons.users, s.my_user_list, () => go('/profile/users')),
            item(LucideIcons.headset, s.support, () => go('/support')),
            item(LucideIcons.shieldCheck, s.privacy_policy, () => go('/page/privacy_policy')),
            item(LucideIcons.info, s.about_us, () => go('/page/about_us')),
            item(LucideIcons.fileText, s.terms, () => go('/page/terms')),
            Divider(color: c.line, indent: 16, endIndent: 16),
            // light or dark in one tap (Profile also has Phone / Light / Dark)
            SwitchListTile(
              secondary: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(Radii.iconBtn)),
                child: Icon(dark ? LucideIcons.moon : LucideIcons.sun, size: 19, color: c.text),
              ),
              title: Text(s.dark_mode, style: context.t.body(size: 15, weight: FontWeight.w600)),
              value: dark,
              onChanged: (v) {
                HapticFeedback.selectionClick();
                ref.read(themeModeProvider.notifier).set(v ? ThemeMode.dark : ThemeMode.light);
              },
            ),
            Divider(color: c.line, indent: 16, endIndent: 16),
            item(LucideIcons.logOut, s.logout, () async {
              // the drawer closes first, so its context and ref are gone by the time the dialog answers:
              // ask on the root navigator and sign out through the provider container
              final container = ProviderScope.containerOf(context, listen: false);
              final rootCtx = Navigator.of(context, rootNavigator: true).context;
              Navigator.pop(context);
              if (rootCtx.mounted && await confirm(rootCtx, '${s.logout}?')) await signOutWith(container);
            }),
            if (p?.isOwner == true) item(LucideIcons.userX, s.delete_acc, () => go('/profile/delete'), color: c.danger),
          ]),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.paddingOf(context).bottom),
          child: Text(Env.brand.toUpperCase(), style: context.t.section.copyWith(fontSize: 15, color: c.muted)),
        ),
      ]),
    );
  }
}

Future<void> signOut(WidgetRef ref) async {
  await Push.unregister(ref.read(apiProvider));
  await _signOutSession();
  ref.invalidate(cartProvider);
  ref.invalidate(homeProvider);
}

/// Same as [signOut], for callers whose widget may already be gone (the side menu).
Future<void> signOutWith(ProviderContainer container) async {
  await Push.unregister(container.read(apiProvider));
  await _signOutSession();
  container.invalidate(cartProvider);
  container.invalidate(homeProvider);
}

Future<void> _signOutSession() async {
  await Supabase.instance.client.auth.signOut();
  for (final k in prefs.keys.where((k) => '$k'.startsWith('home_') || k == 'profile' || k == 'cart_note').toList()) {
    await prefs.delete(k);
  }
}

/// Initials in a circle (PRD 6.3 header avatar).
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.initials, this.size = 40, this.inverse = false});
  final String initials;
  final double size;
  final bool inverse;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: inverse ? c.onPrimary : c.primary, shape: BoxShape.circle),
      child: Text(initials,
          style: TextStyle(
              fontFamily: 'BigShoulders', fontWeight: FontWeight.w800, fontSize: size * .42, color: inverse ? c.primary : c.onPrimary)),
    );
  }
}
