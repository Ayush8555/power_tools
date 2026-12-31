import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/media.dart';
import '../../core/data/models.dart';
import '../../core/services/push.dart';
import '../../core/state/providers.dart';
import '../../core/theme/screen_fit.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/graphics.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/product_card.dart';
import '../../core/widgets/shell.dart';
import '../products/catalogue.dart';
import '../products/categories.dart';

bool _sessionStarted = false;

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  StreamSubscription<String>? sub;

  @override
  void initState() {
    super.initState();
    sub = Push.opened.stream.listen((p) => mounted ? context.push(p) : null);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (Push.pendingOpen != null && mounted) {
        context.push(Push.pendingOpen!);
        Push.pendingOpen = null;
      }
      if (_sessionStarted) return;
      _sessionStarted = true;
      final api = ref.read(apiProvider);
      unawaited(Push.register(api));
      // the Products tab and cart are ready before the customer taps them
      ref.read(categoryTreeProvider);
      ref.read(cartProvider);
      try {
        final info = await PackageInfo.fromPlatform();
        await api.touchLogin(info.version, null);
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  void _maybeReminder(HomeFeed f) {
    final n = ref.read(homeProvider.notifier);
    final r = f.reminder;
    if (r == null || n.reminderShown) return;
    n.reminderShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showReminder(context, ref, r);
    });
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(homeProvider);
    final c = context.c;
    if (feed.hasValue) _maybeReminder(feed.value!);
    return Scaffold(
      backgroundColor: c.bg,
      body: feed.when(
        skipLoadingOnRefresh: true,
        skipLoadingOnReload: true,
        loading: () => const _HomeSkeleton(),
        error: (e, _) => SafeArea(child: ErrorRetry(onRetry: () => ref.invalidate(homeProvider))),
        data: (f) => RefreshIndicator(
          onRefresh: () async {
            await ref.read(homeProvider.notifier).refresh();
            ref.invalidate(cartProvider);
          },
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(child: _Header(f)),
            SliverToBoxAdapter(child: _Slider(f)),
            SliverToBoxAdapter(
              child: SectionHeader(title: context.s.category_list, onAll: () => context.go('/products')),
            ),
            SliverToBoxAdapter(child: _CategoryGrid(f.categories)),
            SliverToBoxAdapter(child: _CatalogRow(f)),
            for (final s in f.sections) ...[
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: s.title,
                  onAll: () => context.push('/section/${s.key}?title=${Uri.encodeComponent(s.title)}'),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 268,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: Gap.side),
                    itemCount: s.products.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => Appear(index: i, child: HomeProductCard(s.products[i])),
                  ),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 110)),
          ]),
        ),
      ),
    );
  }
}

/// Header from the Workshop Kraft design: avatar (opens menu), greeting, bell / cart / QR, search with "#6468" hint.
class _Header extends ConsumerWidget {
  const _Header(this.f);
  final HomeFeed f;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = context.s;
    final p = ref.watch(profileProvider).value ?? f.profile;
    final unread = ref.watch(unreadProvider);
    final cart = ref.watch(cartCountProvider);
    final first = p.userName.trim().split(RegExp(r'\s+')).first;
    final greet = p.greeting == 'salam' ? s.greet_salam(first) : s.greet_namaste(first);
    return Container(
      color: c.primary,
      child: Stack(children: [
       ToolPattern(color: c.onPrimary, opacity: .07),
       Padding(
      padding: EdgeInsets.fromLTRB(Gap.side, MediaQuery.paddingOf(context).top + 8, Gap.side, 14),
      child: Column(children: [
        Row(children: [
          Semantics(
            button: true,
            label: s.profile,
            child: GestureDetector(onTap: () => shellScaffoldKey.currentState?.openDrawer(), child: Avatar(initials: p.initials, size: 38, inverse: true)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
               Icon(dayIcon(), size: 15, color: const Color(0xFFF5C27A)),
               const SizedBox(width: 6),
               Flexible(child: HandWrite(greet,
                  id: 'home-greet',
                  maxLines: 1,
                  delay: const Duration(milliseconds: 150),
                  duration: const Duration(milliseconds: 1100),
                  style: HandWrite.hand(TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.1, color: c.onPrimary.withValues(alpha: .85))))),
              ]),
              Text(p.displayName, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: context.t.section.copyWith(color: c.onPrimary, fontSize: 18)),
            ]),
          ),
          BarIcon(icon: LucideIcons.bell, label: s.notifications, dot: unread > 0, onTap: () => context.push('/notifications')),
          BarIcon(icon: LucideIcons.shoppingCart, label: s.nav_cart, badge: cart, onTap: () => context.go('/cart')),
          if (canScan) BarIcon(icon: LucideIcons.scanLine, label: s.scan_title, onTap: () => context.push('/scan')),
        ]),
        const SizedBox(height: 12),
        Material(
          color: c.onPrimary,
          borderRadius: BorderRadius.circular(Radii.input),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.input),
            onTap: () => context.push('/search'),
            child: SizedBox(
              height: 44,
              child: Row(children: [
                const SizedBox(width: 12),
                Icon(LucideIcons.search, size: 20, color: c.muted),
                const SizedBox(width: 10),
                Expanded(child: Text(s.search_hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.body(color: c.muted))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(Radii.smallBtn)),
                  child: Text('#6468', style: context.t.code.copyWith(color: c.muted)),
                ),
                if (canScan)
                  IconButton(
                    tooltip: s.scan_title,
                    onPressed: () => context.push('/scan'),
                    icon: Icon(LucideIcons.qrCode, size: 20, color: c.text),
                  )
                else
                  const SizedBox(width: 10),
              ]),
            ),
          ),
        ),
      ]),
       ),
      ]),
    );
  }
}

/// Banners from the admin; with none, the five newest products as kraft-coloured slides.
class _Slider extends ConsumerStatefulWidget {
  const _Slider(this.f);
  final HomeFeed f;
  @override
  ConsumerState<_Slider> createState() => _SliderState();
}

class _SliderState extends ConsumerState<_Slider> {
  final page = PageController();
  int i = 0;
  Timer? t;

  int get count => widget.f.banners.isNotEmpty ? widget.f.banners.length : widget.f.slides.length;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || count < 2 || !page.hasClients) return;
      page.animateToPage((i + 1) % count, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox(height: 8);
    final c = context.c;
    final lang = ref.watch(langProvider);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(children: [
        SizedBox(
          // phone: the usual wide slide; tablet: no taller than a phone's, so it does not fill the screen
          height: math.min((MediaQuery.sizeOf(context).width - Gap.side * 2) * 6.8 / 16, 210),
          child: PageView.builder(
            controller: page,
            itemCount: count,
            onPageChanged: (v) => setState(() => i = v),
            itemBuilder: (_, k) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.side),
              child: widget.f.banners.isNotEmpty ? _banner(widget.f.banners[k]) : _productSlide(widget.f.slides[k], k, lang),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var k = 0; k < count; k++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: k == i ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(color: k == i ? c.accentStrong : c.surface3, borderRadius: BorderRadius.circular(3)),
            ),
        ]),
      ]),
    );
  }

  Widget _banner(Map<String, dynamic> b) {
    return GestureDetector(
      onTap: () => openLink(context, b['link_type'] as String?, b['link_value'] as String?, (p) => context.push(p)),
      child: Stack(fit: StackFit.expand, children: [
        TileImage(b['image_url'] as String?, padding: 0, fit: BoxFit.cover, memWidth: 1200),
        if (b['title'] != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 18, 14, 10),
              decoration: const BoxDecoration(
                color: Color(0x991B1712),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(Radii.card)),
              ),
              child: Text(b['title'] as String, maxLines: 2, style: context.t.bannerHeadline.copyWith(color: const Color(0xFFF5EEE1), fontSize: 20)),
            ),
          ),
      ]),
    );
  }

  Widget _productSlide(Product p, int k, String lang) {
    final bc = AppColors.banners[k % 3];
    return Material(
      color: bc.bg,
      borderRadius: BorderRadius.circular(Radii.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/product/${p.id}'),
        child: Row(children: [
          Expanded(
            flex: 11,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: bc.tag, borderRadius: BorderRadius.circular(4)),
                  child: Text(context.s.new_tag, style: context.t.body(size: 11, weight: FontWeight.w800, color: const Color(0xFF1B1712))),
                ),
                const SizedBox(height: 8),
                Flexible(
                  // as many whole lines as fit (one or two), so a long name ends in "…" instead of being cut through
                  child: LayoutBuilder(builder: (context, box) {
                    final style = context.t.bannerHeadline.copyWith(color: bc.text);
                    final line = (style.fontSize ?? 26) * (style.height ?? 1.1) * MediaQuery.textScalerOf(context).scale(1);
                    final lines = ((box.maxHeight + 1) / line).floor().clamp(1, 2);
                    return Text(p.name(lang).toUpperCase(), maxLines: lines, overflow: TextOverflow.ellipsis, style: style);
                  }),
                ),
                const SizedBox(height: 4),
                Text(inr(p.price), style: context.t.body(size: 15, weight: FontWeight.w700, color: bc.text)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: bc.ctaBg, borderRadius: BorderRadius.circular(Radii.smallBtn)),
                  child: Text(context.s.view, style: context.t.body(size: 13, weight: FontWeight.w700, color: bc.ctaText)),
                ),
              ]),
            ),
          ),
          Expanded(
            flex: 9,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
              child: Container(
                decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(Radii.card)),
                child: TileImage(p.imageUrl, padding: 8, memWidth: 600, radius: Radii.card),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid(this.cats);
  final List<CategoryNode> cats;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final width = MediaQuery.sizeOf(context).width - Gap.side * 2;
    // more across on a big screen, but never more columns than there are categories
    final cols = math.min(gridColumns(width, 82, min: 4, max: 8), math.max(4, cats.length));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gap.side),
      child: GridView.builder(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: cats.length,
        // four across on a phone, more on a big screen; each tile square with its name under it
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: (width - (cols - 1) * 10) / cols + 34 * MediaQuery.textScalerOf(context).scale(1)),
        itemBuilder: (_, i) {
          final k = cats[i];
          return InkWell(
            borderRadius: BorderRadius.circular(Radii.card),
            onTap: () => context.push('/category/${k.id}'),
            child: Column(children: [
              AspectRatio(aspectRatio: 1, child: TileImage(k.image, padding: 8)),
              const SizedBox(height: 6),
              Text(k.name.toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.t.body(size: 11, weight: FontWeight.w700, color: c.text).copyWith(height: 1.15)),
            ]),
          );
        },
      ),
    );
  }
}

/// CATALOG tiles (admin PDFs + generated catalogue) and HELP, as in the reference flow.
class _CatalogRow extends ConsumerWidget {
  const _CatalogRow(this.f);
  final HomeFeed f;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final s = context.s;
    Widget tile(IconData icon, String tag, String label, VoidCallback onTap, {bool accent = false}) => InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: onTap,
          child: Container(
            height: 92,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.card), border: Border.all(color: c.line)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              // a category name may take two short lines, so "CORDLESS TOOLS" is read whole
              SizedBox(
                height: 22 * MediaQuery.textScalerOf(context).scale(1),
                child: Center(
                  child: Text(tag, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                      style: context.t.body(size: 9.5, weight: FontWeight.w800, color: c.accent).copyWith(height: 1.1)),
                ),
              ),
              const SizedBox(height: 4),
              Icon(icon, size: 22, color: accent ? c.accent : c.text),
              const SizedBox(height: 6),
              // shrinks a little on narrow phones instead of cutting the word ("CATALO…")
              FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: context.t.body(size: 11.5, weight: FontWeight.w700))),
            ]),
          ),
        );
    // the shop's own PDFs first, then one made on the phone for every category, then everything
    final uploaded = f.catalogues;
    final named = {for (final k in uploaded) (k['title'] as String? ?? '').trim().toLowerCase()};
    final tiles = <Widget>[
      tile(LucideIcons.fileDown, s.all.toUpperCase(), s.catalog, () => showDownloadCatalogue(context, ref, title: s.all)),
      for (final k in uploaded)
        tile(LucideIcons.bookOpen, (k['title'] as String? ?? '').toUpperCase(), s.catalog, () {
          // web: the browser's own PDF viewer, in a new tab; phones: the app's viewer
          if (kIsWeb) {
            launchUrl(Uri.parse(mediaUrl(k['pdf_url'] as String)!), webOnlyWindowName: '_blank');
          } else {
            context.push('/catalogue?url=${Uri.encodeComponent(k['pdf_url'] as String)}&title=${Uri.encodeComponent(k['title'] as String? ?? '')}');
          }
        }),
      for (final k in f.categories)
        if (!named.contains(k.name.trim().toLowerCase()))
          tile(LucideIcons.bookOpen, k.name.toUpperCase(), s.catalog, () => showDownloadCatalogue(context, ref, title: k.name, categoryId: k.id)),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: LayoutBuilder(builder: (context, box) {
        // Help stays put on the right; the catalogues slide sideways, the next one peeking in so it is clear there are more
        const gap = 8.0;
        final w = (box.maxWidth - Gap.side * 2 - gap * 3) / 4;
        final listWidth = box.maxWidth - Gap.side - gap - w - Gap.side;
        final tw = tiles.length <= 3 ? (listWidth - gap * 2) / 3 : (listWidth - gap * 3) / 3.4;
        return Row(children: [
          Expanded(
            child: SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(left: Gap.side),
                itemCount: tiles.length,
                separatorBuilder: (_, _) => const SizedBox(width: gap),
                itemBuilder: (_, i) => SizedBox(width: tw, child: tiles[i]),
              ),
            ),
          ),
          const SizedBox(width: gap),
          SizedBox(width: w, child: tile(LucideIcons.headset, s.contact.toUpperCase(), s.help, () => _help(context, f.settings), accent: true)),
          const SizedBox(width: Gap.side),
        ]);
      }),
    );
  }

  void _help(BuildContext context, Map<String, dynamic> st) {
    final s = context.s;
    final phone = st['support_phone'] as String?;
    final wa = st['support_whatsapp'] as String?;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (phone?.isNotEmpty ?? false)
            ListTile(leading: const Icon(LucideIcons.phone), title: Text(s.call_us), subtitle: Text(phone!),
                onTap: () => launchUrl(Uri.parse('tel:$phone'))),
          if (wa?.isNotEmpty ?? false)
            ListTile(
                leading: const Icon(LucideIcons.messageCircle),
                title: Text(s.whatsapp_us),
                onTap: () => launchUrl(Uri.parse('https://wa.me/${wa!.replaceAll(RegExp(r'\D'), '')}'), mode: LaunchMode.externalApplication)),
          if ((st['support_email'] as String?)?.isNotEmpty ?? false)
            ListTile(
                leading: const Icon(LucideIcons.mail),
                title: Text(s.email),
                subtitle: Text(st['support_email'] as String),
                onTap: () => launchUrl(Uri.parse('mailto:${st['support_email']}'))),
          ListTile(
              leading: const Icon(LucideIcons.messageSquareText),
              title: Text(s.write_to_us),
              onTap: () {
                Navigator.pop(context);
                context.push('/support');
              }),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(children: [
      Container(color: c.primary, height: MediaQuery.paddingOf(context).top + 136),
      Expanded(
        child: Skeleton(
          child: ListView(padding: const EdgeInsets.all(16), physics: const NeverScrollableScrollPhysics(), children: [
            const AspectRatio(aspectRatio: 16 / 7.4, child: Bone(r: 10)),
            const SizedBox(height: 26),
            const Bone(w: 140, h: 18),
            const SizedBox(height: 14),
            Row(children: List.generate(4, (_) => const Expanded(child: Padding(padding: EdgeInsets.all(5), child: AspectRatio(aspectRatio: .8, child: Bone(r: 10)))))),
            const SizedBox(height: 20),
            const Bone(h: 96, r: 10),
          ]),
        ),
      ),
    ]);
  }
}

/// Reminder pop-up (PRD 6.4): image, title, message, one button. Closing it records a dismissal.
Future<void> showReminder(BuildContext context, WidgetRef ref, Map<String, dynamic> r) async {
  final c = context.c;
  final api = ref.read(apiProvider);
  final id = r['id'] as String;
  var clicked = false;
  await showDialog<void>(
    context: context,
    builder: (d) => Dialog(
      clipBehavior: Clip.antiAlias,
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Stack(children: [
          if (r['image_url'] != null)
            AspectRatio(aspectRatio: 16 / 10, child: TileImage(r['image_url'] as String?, radius: 0, padding: 0, fit: BoxFit.cover, memWidth: 900))
          else
            Container(height: 10, color: c.accentStrong),
          Positioned(
            right: 6,
            top: 6,
            child: IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: c.primary, foregroundColor: c.onPrimary),
              tooltip: context.s.close,
              onPressed: () => Navigator.pop(d),
              icon: const Icon(LucideIcons.x, size: 18),
            ),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(headingCase(context, r['title'] as String? ?? ''), style: context.t.section),
            const SizedBox(height: 8),
            Text(r['message'] as String? ?? '', style: context.t.body(size: 15, color: c.text2)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
          child: FilledButton(
            onPressed: () {
              clicked = true;
              Navigator.pop(d);
            },
            child: Text(r['button_text'] as String? ?? context.s.view),
          ),
        ),
      ]),
    ),
  );
  unawaited(api.dismissReminder(id, clicked: clicked).catchError((_) {}));
  if (clicked && context.mounted) {
    await openLink(context, r['link_type'] as String?, r['link_value'] as String?, (p) => context.push(p));
  }
}
