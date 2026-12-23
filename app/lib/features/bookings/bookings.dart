import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/models.dart';
import '../../core/env.dart';
import '../../core/services/pdfs.dart';
import '../../core/state/providers.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/graphics.dart';
import '../../core/widgets/scenes.dart';
import '../../core/widgets/product_card.dart';

/// Bookings tab (PRD 6.13): Upcoming / Completed.
class BookingsScreen extends ConsumerStatefulWidget {
  const BookingsScreen({super.key});
  @override
  ConsumerState<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends ConsumerState<BookingsScreen> {
  bool open = true;
  final keys = {true: GlobalKey<_BookingListState>(), false: GlobalKey<_BookingListState>()};

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    return Scaffold(
      backgroundColor: c.bg,
      appBar: KAppBar(title: s.nav_bookings, actions: [
        BarIcon(icon: LucideIcons.shoppingCart, label: s.nav_cart, badge: ref.watch(cartCountProvider), onTap: () => context.go('/cart')),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.side, 12, Gap.side, 4),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(Radii.chip)),
            child: Row(children: [
              for (final (v, label) in [(true, s.tab_upcoming), (false, s.tab_completed)])
                Expanded(
                  child: Semantics(
                    selected: open == v,
                    button: true,
                    child: GestureDetector(
                      onTap: () {
                        if (open == v) return;
                        setState(() => open = v);
                        // a booking may have moved tabs since this list loaded (cancelled, completed): show it fresh
                        keys[v]!.currentState?.reload();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: open == v ? c.primary : Colors.transparent, borderRadius: BorderRadius.circular(Radii.chip)),
                        child: Text(label, style: context.t.body(weight: FontWeight.w700, color: open == v ? c.onPrimary : c.text2)),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        Expanded(
          child: IndexedStack(index: open ? 0 : 1, children: [
            _BookingList(key: keys[true], open: true),
            _BookingList(key: keys[false], open: false),
          ]),
        ),
      ]),
    );
  }
}

class _BookingList extends ConsumerStatefulWidget {
  const _BookingList({super.key, required this.open});
  final bool open;
  @override
  ConsumerState<_BookingList> createState() => _BookingListState();
}

class _BookingListState extends ConsumerState<_BookingList> {
  final items = <Booking>[];
  int page = 0;
  bool loading = false, done = false, failed = false, first = true;
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 500) _more();
    });
    _more();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    setState(() {
      items.clear();
      page = 0;
      done = false;
      first = true;
      failed = false;
    });
    await _more();
  }

  Future<void> _more() async {
    if (loading || done) return;
    setState(() => loading = true);
    try {
      final r = await ref.read(apiProvider).bookings(open: widget.open, page: page);
      if (!mounted) return;
      setState(() {
        items.addAll(r);
        page++;
        done = r.length < 20;
        first = false;
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (first && failed) return ErrorRetry(onRetry: reload);
    if (first) {
      return Skeleton(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: List.generate(4, (_) => const Padding(padding: EdgeInsets.only(bottom: 12), child: Bone(h: 150, r: 10))),
        ),
      );
    }
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: reload,
        child: ListView(children: [
          SizedBox(
            height: 420,
            child: EmptyState(
              art: Art.clipboard(context),
              title: context.s.no_data,
              action: context.s.browse_products,
              onAction: () => context.go('/products'),
            ),
          ),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView.builder(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(Gap.side, 8, Gap.side, 110),
        itemCount: items.length + 1,
        itemBuilder: (_, i) {
          if (i == items.length) {
            return done ? const SizedBox.shrink() : const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
          }
          return BookingCard(items[i], onBack: reload);
        },
      ),
    );
  }
}

/// Booking card: status with tick, yellow amount badge, first item, customer line, 5-dot progress.
class BookingCard extends ConsumerWidget {
  const BookingCard(this.b, {super.key, this.onBack});
  final Booking b;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final c = context.c;
    final lang = ref.watch(langProvider);
    return KCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: () async {
        await context.push('/booking/${b.id}');
        onBack?.call();
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: StatusChip(b.status)),
          AmountBadge(b.total),
        ]),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TileImage(b.firstThumb, size: 52, padding: 4),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text((b.firstItem ?? '').toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.productName),
              if (b.itemCount > 1) Text(s.items_count(b.itemCount), style: context.t.label),
              const SizedBox(height: 2),
              Text.rich(TextSpan(children: [
                TextSpan(text: '${s.booking_id}: ', style: context.t.label),
                TextSpan(text: '#${b.no}', style: context.t.code.copyWith(color: c.accent)),
              ])),
            ]),
          ),
        ]),
        const SizedBox(height: 8),
        Text(b.customerLine, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.body(size: 12.5, color: c.text2)),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: Text('${s.placed_at} ${dateTime(b.placedAt, lang)}', style: context.t.label)),
          Text(s.view_details, style: context.t.body(size: 13, weight: FontWeight.w700, color: c.info)),
        ]),
        const SizedBox(height: 10),
        StepDots(b),
      ]),
    );
  }
}

class AmountBadge extends StatelessWidget {
  const AmountBadge(this.v, {super.key});
  final num v;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xFFF6D76B), borderRadius: BorderRadius.circular(Radii.smallBtn)),
        child: Text(inr(v), style: context.t.body(size: 12.5, weight: FontWeight.w800, color: const Color(0xFF1B1712))),
      );
}

/// pending → confirmed → packed → dispatched → completed as 5 dots joined by a line.
class StepDots extends StatelessWidget {
  const StepDots(this.b, {super.key, this.labels = false});
  final Booking b;
  final bool labels;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final cancelled = b.status == 'cancelled';
    final idx = cancelled ? -1 : b.stepIndex;
    final names = [s.st_pending, s.st_confirmed, s.st_packed, s.st_dispatched, s.st_completed];
    final at = {for (final t in b.timeline) t['status'] as String: parseDate(t['at'])};
    // dates in the app's language (Hindi/Telugu month names; English and Hinglish stay English)
    final loc = Localizations.localeOf(context);
    final dateLang = loc.scriptCode == 'Latn' ? 'en' : loc.languageCode;
    // the green line runs from the first step to the current one when the card appears
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Column(children: [
      TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1 : 0, end: 1),
        duration: Duration(milliseconds: 250 + 170 * (idx < 0 ? 0 : idx)),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) {
          final reach = v * (idx < 0 ? 0 : idx); // how far along the steps the green has got
          return Row(children: [
            for (var i = 0; i < 5; i++) ...[
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: i == idx && reach >= i ? 14 : 10,
                height: i == idx && reach >= i ? 14 : 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cancelled ? c.surface3 : (i <= idx && reach >= i - .001 ? c.success : c.surface3),
                  border: i == idx && reach >= i ? Border.all(color: c.success.withValues(alpha: .35), width: 3) : null,
                ),
              ),
              if (i < 4)
                Expanded(
                  child: Stack(children: [
                    Container(height: 2.5, color: c.surface3),
                    if (!cancelled && i < idx)
                      FractionallySizedBox(widthFactor: (reach - i).clamp(0.0, 1.0), child: Container(height: 2.5, color: c.success)),
                  ]),
                ),
            ],
          ]);
        },
      ),
      const SizedBox(height: 4),
      if (labels)
        Row(children: [
          for (var i = 0; i < 5; i++)
            Expanded(
              // each label keeps to its own fifth of the row and wraps there (long Telugu words used to run into the next)
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(crossAxisAlignment: i == 0 ? CrossAxisAlignment.start : (i == 4 ? CrossAxisAlignment.end : CrossAxisAlignment.center), children: [
                  // one line, shrunk to fit if needed: long Telugu words must not break in the middle
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(names[i],
                        maxLines: 1,
                        style: context.t.body(size: 10.5, weight: i == idx ? FontWeight.w700 : FontWeight.w500, color: i <= idx ? c.text : c.muted)),
                  ),
                  if (at[bookingSteps[i]] != null)
                    Text(dateOnly(at[bookingSteps[i]]!, dateLang),
                        textAlign: i == 0 ? TextAlign.start : (i == 4 ? TextAlign.end : TextAlign.center),
                        style: context.t.body(size: 9.5, color: c.muted)),
                ]),
              ),
            ),
        ])
      else
        Align(
          alignment: Alignment(idx < 0 ? 1 : -1 + idx * .5, 0),
          child: Text(cancelled ? s.st_cancelled : names[idx.clamp(0, 4)],
              style: context.t.body(size: 10.5, weight: FontWeight.w600, color: cancelled ? c.danger : c.success)),
        ),
    ]);
  }
}

/// Bookings opened before: shown at once when opened again, while the fresh status loads behind them.
final _bookingSeen = <String, Booking>{};
final bookingProvider = StreamProvider.autoDispose.family<Booking?, String>((ref, id) async* {
  final known = _bookingSeen[id];
  if (known != null) yield known;
  try {
    final b = await ref.read(apiProvider).booking(id);
    if (b != null) {
      _bookingSeen.remove(id);
      _bookingSeen[id] = b;
      if (_bookingSeen.length > 50) _bookingSeen.remove(_bookingSeen.keys.first);
    }
    yield b;
  } catch (e) {
    if (known == null) rethrow;
  }
});

/// Booking details (PRD 6.14).
class BookingDetailScreen extends ConsumerWidget {
  const BookingDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final c = context.c;
    final lang = ref.watch(langProvider);
    final async = ref.watch(bookingProvider(id));
    return Scaffold(
      backgroundColor: c.bg,
      appBar: KAppBar(title: async.value == null ? s.view_details : '${s.booking_id} #${async.value!.no}', actions: [
        if (async.value != null)
          BarIcon(icon: LucideIcons.fileDown, label: s.booking_document, onTap: () => _bookingPdf(context, ref, async.value!)),
      ]),
      body: async.when(
        loading: () => const Padding(padding: EdgeInsets.all(16), child: ProductRowSkeleton(count: 3)),
        error: (_, _) => ErrorRetry(onRetry: () => ref.invalidate(bookingProvider(id))),
        data: (b) {
          if (b == null) return EmptyState(art: Art.noData(context), title: s.no_data);
          final d = b.dispatch;
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(bookingProvider(id)),
            child: ListView(padding: const EdgeInsets.fromLTRB(Gap.side, 12, Gap.side, 40), children: [
              StatusBanner(status: b.status, no: b.no),
              const SizedBox(height: 12),
              KCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Expanded(child: StatusChip(b.status)), AmountBadge(b.total)]),
                  const SizedBox(height: 8),
                  InfoRow(s.booking_id, '#${b.no}', bold: true),
                  InfoRow(s.placed_at, dateTime(b.placedAt, lang)),
                  Text(b.customerLine, style: context.t.body(size: 12.5, color: c.text2)),
                ]),
              ),
              const SizedBox(height: 12),
              for (final it in b.items) _ItemRow(it),
              if ((b.cartNote ?? '').isNotEmpty) ...[
                const SizedBox(height: 4),
                KCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${s.cart_instructions}:', style: context.t.body(weight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(b.cartNote!, style: context.t.body(color: c.text2)),
                  ]),
                ),
              ],
              SectionHeader(title: s.order_status, padding: const EdgeInsets.only(top: 18, bottom: 8)),
              KCard(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
                child: b.status == 'cancelled'
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        StatusChip(b.status),
                        if ((b.cancelReason ?? '').isNotEmpty) Text('${s.reason}: ${b.cancelReason}', style: context.t.body(color: c.text2)),
                      ])
                    : StepDots(b, labels: true),
              ),
              const SizedBox(height: 12),
              KCard(
                child: Column(children: [
                  InfoRow(s.subtotal, inr(b.subtotal)),
                  if (b.specialSaved > 0) InfoRow(s.discount, inr(b.specialSaved), valueColor: c.success),
                  if (b.couponDiscount > 0) InfoRow('${s.coupon_discount} ${b.couponCode ?? ''}', '- ${inr(b.couponDiscount)}', valueColor: c.success),
                  if (b.extraDiscount > 0)
                    InfoRow('${s.extra_discount}${(b.extraNote ?? '').isEmpty ? '' : ' (${b.extraNote})'}', '- ${inr(b.extraDiscount)}',
                        valueColor: c.success),
                  Divider(color: c.line),
                  InfoRow(s.total_amount, inr(b.total), bold: true, valueColor: c.accent),
                ]),
              ),
              if (d != null) ...[
                SectionHeader(title: s.dispatcher_details, padding: const EdgeInsets.only(top: 18, bottom: 8)),
                KCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (d['transport'] != null) InfoRow(s.transport, '${d['transport']}'),
                    if (d['vehicle_no'] != null) InfoRow(s.vehicle_no, '${d['vehicle_no']}'),
                    if (d['lr_no'] != null) InfoRow(s.lr_no, '${d['lr_no']}'),
                    if (d['remarks'] != null) InfoRow(s.remarks, '${d['remarks']}'),
                    if (d['document_url'] != null) ...[
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        onPressed: () => _openDoc(context, ref, b, d['document_url'] as String),
                        icon: const Icon(LucideIcons.paperclip, size: 18),
                        label: Text(s.document),
                      ),
                    ],
                  ]),
                ),
              ],
              if (b.challans.isNotEmpty) ...[
                SectionHeader(title: s.challan, padding: const EdgeInsets.only(top: 18, bottom: 8)),
                for (final ch in b.challans)
                  KCard(
                    margin: const EdgeInsets.only(bottom: 8),
                    onTap: () => _challan(context, ref, b, ch),
                    child: Row(children: [
                      Icon(LucideIcons.receiptText, color: ch['is_cancelled'] == true ? c.danger : c.accent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${ch['challan_no']}', style: context.t.code),
                          Text('${dateOnly(parseDate(ch['date']) ?? DateTime.now(), lang)} · ${inr(numOf(ch['net_amount']))}',
                              style: context.t.label),
                        ]),
                      ),
                      if (ch['is_cancelled'] == true) Text(s.st_cancelled, style: context.t.body(size: 12, color: c.danger, weight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      Icon(LucideIcons.download, size: 18, color: c.text2),
                    ]),
                  ),
              ],
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => _bookingPdf(context, ref, b),
                icon: const Icon(LucideIcons.fileDown, size: 18),
                label: Text(s.booking_document),
              ),
              if (b.status == 'pending') ...[
                const SizedBox(height: 10),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: c.danger),
                  onPressed: () => _cancel(context, ref, b),
                  icon: const Icon(LucideIcons.circleX, size: 18),
                  label: Text(s.cancel_booking),
                ),
              ],
            ]),
          );
        },
      ),
    );
  }

  Future<(String, String, String)> _shop(WidgetRef ref) async {
    final st = ref.read(homeProvider).value?.settings ?? await ref.read(apiProvider).publicSettings();
    return (
      (st['shop_name'] as String?) ?? Env.brand,
      [st['address'], st['support_phone']].whereType<String>().where((e) => e.isNotEmpty).join(' · '),
      (st['gstin'] as String?) ?? '',
    );
  }

  Future<void> _bookingPdf(BuildContext context, WidgetRef ref, Booking b) async {
    toast(context, context.s.preparing);
    try {
      final (shop, addr, _) = await _shop(ref);
      final bytes = await Pdfs.booking(b, shop: shop, address: addr);
      await Printing.sharePdf(bytes: bytes, filename: 'Booking_${b.no}.pdf');
    } catch (_) {
      if (context.mounted) toast(context, context.s.error_generic, error: true);
    }
  }

  Future<void> _openDoc(BuildContext context, WidgetRef ref, Booking b, String path) async {
    try {
      final url = await ref.read(apiProvider).documentUrl(b.id, path);
      if (url != null) await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (context.mounted) toast(context, context.s.error_generic, error: true);
    }
  }

  Future<void> _challan(BuildContext context, WidgetRef ref, Booking b, Map<String, dynamic> ch) async {
    final path = ch['pdf_url'] as String?;
    if (path != null && path.isNotEmpty) return _openDoc(context, ref, b, path);
    toast(context, context.s.preparing);
    try {
      final (shop, addr, gstin) = await _shop(ref);
      final bytes = await Pdfs.challan(ch, b, shop: shop, address: addr, gstin: gstin);
      await Printing.sharePdf(bytes: bytes, filename: '${ch['challan_no']}.pdf');
    } catch (_) {
      if (context.mounted) toast(context, context.s.error_generic, error: true);
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref, Booking b) async {
    final s = context.s;
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s.cancel_confirm),
        content: TextField(controller: reason, maxLength: 200, decoration: InputDecoration(labelText: s.cancel_reason_hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(s.no)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.c.danger),
            onPressed: () => Navigator.pop(d, true),
            child: Text(s.cancel_booking),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiProvider).cancelBooking(b.id, reason.text.trim().isEmpty ? null : reason.text.trim());
      _bookingSeen.remove(b.id); // show the new status, not the remembered one
      ref.invalidate(bookingProvider(b.id));
      if (context.mounted) toast(context, s.st_cancelled);
    } catch (_) {
      if (context.mounted) toast(context, s.error_generic, error: true);
    }
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(this.it);
  final Map<String, dynamic> it;
  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    final qty = it['qty'] as int? ?? 0;
    final disp = it['qty_dispatched'] as int? ?? 0;
    return KCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      onTap: it['product_id'] == null ? null : () => context.push('/product/${it['product_id']}'),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TileImage(it['thumb_url'] as String?, size: 64),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${it['name']}'.toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.productName),
            const SizedBox(height: 4),
            CodeBadge('${it['code']}'),
            const SizedBox(height: 4),
            Text(s.price_x_qty(inr(numOf(it['unit_price'])), qty, inr(numOf(it['line_total']))),
                style: context.t.body(size: 12.5, weight: FontWeight.w600, color: c.text2)),
            if (disp > 0) Text(s.dispatched_qty(disp), style: context.t.body(size: 12, color: c.success, weight: FontWeight.w600)),
            if ((it['item_note'] as String?)?.isNotEmpty ?? false)
              Text('${s.item_note}: ${it['item_note']}', style: context.t.body(size: 12, color: c.muted)),
          ]),
        ),
      ]),
    );
  }
}

/// Pending tab (PRD 6.15): items not dispatched yet. Add to Cart when back in stock, or Remove.
class PendingScreen extends ConsumerStatefulWidget {
  const PendingScreen({super.key});
  @override
  ConsumerState<PendingScreen> createState() => _PendingScreenState();
}

final pendingProvider = FutureProvider.autoDispose<List<PendingItem>>((ref) => ref.read(apiProvider).pending());

class _PendingScreenState extends ConsumerState<PendingScreen> {
  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    final lang = ref.watch(langProvider);
    final async = ref.watch(pendingProvider);
    return Scaffold(
      backgroundColor: c.bg,
      appBar: KAppBar(title: s.booking_pending_items, actions: [
        BarIcon(icon: LucideIcons.shoppingCart, label: s.nav_cart, badge: ref.watch(cartCountProvider), onTap: () => context.go('/cart')),
      ]),
      body: async.when(
        loading: () => const Padding(padding: EdgeInsets.all(16), child: ProductRowSkeleton()),
        error: (_, _) => ErrorRetry(onRetry: () => ref.invalidate(pendingProvider)),
        data: (list) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(pendingProvider),
          child: list.isEmpty
              ? ListView(children: [SizedBox(height: 460, child: EmptyState(art: Art.box(context), title: s.no_data))])
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(Gap.side, 12, Gap.side, 110),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final p = list[i];
                    return KCard(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      onTap: () => context.push('/product/${p.productId}'),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        TileImage(p.thumbUrl, size: 88),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(p.name(lang).toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.productName),
                            const SizedBox(height: 4),
                            Row(children: [
                              CodeBadge(p.code),
                              if (p.pcsPerCtn != null) ...[const SizedBox(width: 8), Text('${s.pcs_ctn} ${p.pcsPerCtn}', style: context.t.label)],
                            ]),
                            const SizedBox(height: 4),
                            Text(inrSpaced(p.price), style: context.t.price),
                            Text('${s.pending_qty}: ${p.pendingQty}', style: context.t.body(size: 12.5, weight: FontWeight.w700, color: c.warning)),
                            if (p.bookingNo != null) Text(s.from_booking(p.bookingNo!), style: context.t.label),
                            const SizedBox(height: 8),
                            Row(children: [
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36), padding: EdgeInsets.zero),
                                  onPressed: p.inStock ? () => _toCart(p) : null,
                                  child: Text(p.inStock ? s.add_to_cart : s.out_of_stock, maxLines: 1),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(0, 36), padding: EdgeInsets.zero, foregroundColor: c.danger, side: BorderSide(color: c.danger)),
                                  onPressed: () => _remove(p),
                                  child: Text(s.remove),
                                ),
                              ),
                            ]),
                          ]),
                        ),
                      ]),
                    );
                  },
                ),
        ),
      ),
    );
  }

  Future<void> _toCart(PendingItem p) async {
    try {
      await ref.read(cartProvider.notifier).setQty(p.productId, p.pendingQty);
      if (mounted) toast(context, context.s.added_to_cart);
    } catch (e) {
      if (mounted) toast(context, apiError(context, e, code: p.code), error: true);
    }
  }

  Future<void> _remove(PendingItem p) async {
    if (!await confirm(context, '${context.s.remove}?', danger: true, yes: context.s.remove)) return;
    try {
      await ref.read(apiProvider).removePending(p.id);
      ref.invalidate(pendingProvider);
    } catch (_) {
      if (mounted) toast(context, context.s.error_generic, error: true);
    }
  }
}

/// The dark band at the top of an order: what is happening in a line written by hand, and a moving picture of it
/// (the clock while it waits, the tick, the box being taped, the truck on the road, the trophy).
class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key, required this.status, required this.no});
  final String status;
  final int no;
  @override
  Widget build(BuildContext context) {
    final s = context.s;
    const cream = AppColors.splashCream;
    final line = switch (status) {
      'confirmed' => s.line_confirmed,
      'packed' => s.line_packed,
      'dispatched' => s.line_dispatched,
      'completed' => s.line_completed,
      'cancelled' => s.line_cancelled,
      _ => s.line_pending,
    };
    return Container(
      height: 150,
      decoration: BoxDecoration(color: AppColors.splashBg, borderRadius: BorderRadius.circular(Radii.card + 4)),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        const ToolPattern(color: cream, opacity: .05),
        Positioned(
          right: -40,
          top: -40,
          child: Container(
            width: 230,
            height: 230,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x55C2410C), Color(0x00C2410C)])),
          ),
        ),
        Positioned(right: 4, top: 8, bottom: 4, width: 168, child: Scene.forStatus(status, colors: AppColors.dark)),
        Positioned(
          left: 18,
          top: 0,
          bottom: 0,
          right: 160,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('#$no', style: context.t.section.copyWith(color: const Color(0xFFE8773F), fontSize: 15, letterSpacing: 1)),
            const SizedBox(height: 4),
            HandWrite(line,
                id: 'status-$no-$status',
                maxLines: 3,
                delay: const Duration(milliseconds: 200),
                duration: const Duration(milliseconds: 900),
                style: HandWrite.hand(const TextStyle(fontSize: 23, fontWeight: FontWeight.w700, height: 1.15, color: Color(0xFFF5C27A)))),
          ]),
        ),
      ]),
    );
  }
}
