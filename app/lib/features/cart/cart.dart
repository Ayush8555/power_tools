import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/data/models.dart';
import '../../core/state/providers.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/graphics.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/product_card.dart';

final cartSummaryProvider = FutureProvider.autoDispose.family<CartSummary, String?>((ref, coupon) {
  ref.watch(cartSavedProvider);
  return ref.read(apiProvider).cartSummary(coupon: coupon);
});

/// Cart (PRD 6.12).
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});
  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  // the special instructions survive a reload or a new session on this phone (cleared on logout and after booking)
  final note = TextEditingController(text: prefs.get('cart_note') as String? ?? '');
  final couponCtl = TextEditingController();
  String? coupon;
  bool placing = false;

  @override
  void initState() {
    super.initState();
    note.addListener(() {
      final v = note.text;
      if (v.trim().isEmpty) {
        prefs.delete('cart_note');
      } else if (prefs.get('cart_note') != v) {
        prefs.put('cart_note', v);
      }
    });
  }

  @override
  void dispose() {
    note.dispose();
    couponCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    final cart = ref.watch(cartProvider);
    return Scaffold(
      backgroundColor: c.bg,
      appBar: KAppBar(title: s.cart_title),
      body: cart.when(
        skipLoadingOnRefresh: true,
        skipLoadingOnReload: true,
        loading: () => const Padding(padding: EdgeInsets.all(16), child: ProductRowSkeleton(count: 3)),
        error: (_, _) => ErrorRetry(onRetry: () => ref.invalidate(cartProvider)),
        data: (lines) {
          if (lines.isEmpty) {
            return EmptyState(
              art: Art.emptyCart(context),
              title: s.cart_empty,
              subtitle: s.cart_empty_sub,
              action: s.browse_products,
              onAction: () => context.go('/products'),
            );
          }
          final sum = ref.watch(cartSummaryProvider(coupon));
          final settings = ref.watch(homeProvider).value?.settings ?? const {};
          final couponsOn = settings['coupons_enabled'] == true;
          return RefreshIndicator(
            onRefresh: () => ref.read(cartProvider.notifier).reload(),
            child: ListView(padding: const EdgeInsets.fromLTRB(Gap.side, Gap.m, Gap.side, 110), children: [
              Text('${s.items}: ${lines.length}', style: context.t.label),
              const SizedBox(height: 8),
              for (final l in lines) _CartLineCard(l),
              const SizedBox(height: 8),
              TextField(
                controller: note,
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                decoration: InputDecoration(labelText: s.special_instr, hintText: s.cart_note_hint, alignLabelWithHint: true),
              ),
              if (couponsOn) ...[
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: couponCtl,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\-]'))],
                      decoration: InputDecoration(
                        labelText: s.coupon,
                        hintText: s.coupon_hint,
                        prefixIcon: const Icon(LucideIcons.ticketPercent, size: 20),
                        suffixIcon: coupon == null
                            ? null
                            : IconButton(
                                tooltip: s.remove,
                                icon: const Icon(LucideIcons.x, size: 18),
                                onPressed: () => setState(() {
                                      coupon = null;
                                      couponCtl.clear();
                                    })),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: () => setState(() => coupon = couponCtl.text.trim().isEmpty ? null : couponCtl.text.trim().toUpperCase()),
                      child: Text(s.apply),
                    ),
                  ),
                ]),
              ],
              const SizedBox(height: 12),
              sum.when(
                loading: () => const Skeleton(child: Bone(h: 140, r: 10)),
                error: (_, _) => TextButton(onPressed: () => ref.invalidate(cartSummaryProvider(coupon)), child: Text(s.retry)),
                data: (m) => _Summary(m, coupon: coupon),
              ),
              const SizedBox(height: 16),
              sum.maybeWhen(
                data: (m) {
                  final below = m.minOrder > 0 && m.total < m.minOrder;
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (below)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(s.min_order(inr(m.minOrder)), style: context.t.body(color: c.danger, weight: FontWeight.w600)),
                      ),
                    Shine(
                     radius: Radii.card,
                     child: SizedBox(
                      height: 54,
                      width: double.infinity,
                      child: FilledButton.icon(
                        // a coupon that doesn't apply must be removed (or fixed) before booking
                        onPressed: below || placing || (coupon != null && m.couponError != null) ? null : () => _place(m),
                        icon: placing
                            ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: c.onPrimary))
                            : const Icon(LucideIcons.packageCheck, size: 20),
                        label: Text('${s.place_booking} · ${inr(m.total)}'),
                      ),
                     ),
                    ),
                  ]);
                },
                orElse: () => const SizedBox.shrink(),
              ),
            ]),
          );
        },
      ),
    );
  }

  Future<void> _place(CartSummary m) async {
    final s = context.s;
    if (!(ref.read(onlineProvider).value ?? true)) {
      toast(context, s.needs_internet, error: true);
      return;
    }
    if (!await confirm(context, s.confirm_booking_title, body: s.confirm_booking_msg(inr(m.total)), yes: s.place_booking)) return;
    setState(() => placing = true);
    try {
      final r = await ref.read(apiProvider).placeBooking(note.text.trim().isEmpty ? null : note.text.trim(), coupon);
      note.clear();
      couponCtl.clear();
      coupon = null;
      await ref.read(cartProvider.notifier).reload();
      ref.read(homeProvider.notifier).refresh();
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      await _success(r['id'] as String, r['booking_no'], numOf(r['total']));
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      if (_isNetwork(msg)) {
        // The answer may have been lost after the booking was saved: look before saying it failed, so the customer
        // never books the same cart twice.
        final b = await _bookingJustPlaced(m.total);
        if (!mounted) return;
        await ref.read(cartProvider.notifier).reload().catchError((_) {});
        if (b != null) {
          note.clear();
          couponCtl.clear();
          coupon = null;
          ref.read(homeProvider.notifier).refresh();
          if (!mounted) return;
          HapticFeedback.mediumImpact();
          await _success(b.id, b.no, b.total);
        } else if (mounted) {
          toast(context, s.booking_unsure, error: true);
        }
        return;
      }
      if (msg.contains('price')) {
        toast(context, s.prices_updated);
        ref.invalidate(cartProvider);
      } else if (msg.contains('coupon')) {
        toast(context, s.coupon_invalid, error: true);
      } else {
        toast(context, apiError(context, e), error: true);
        ref.invalidate(cartProvider);
      }
    } finally {
      if (mounted) setState(() => placing = false);
    }
  }

  static bool _isNetwork(String m) =>
      m.contains('TimeoutException') || m.contains('SocketException') || m.contains('ClientException') || m.contains('Failed host lookup');

  /// The booking this cart just became, if the server saved it (a few tries while the line recovers).
  Future<Booking?> _bookingJustPlaced(num total) async {
    for (var i = 0; i < 4; i++) {
      try {
        final b = await ref.read(apiProvider).latestBooking(within: const Duration(minutes: 3));
        return b != null && (b.total - total).abs() < 1 ? b : null;
      } catch (_) {
        await Future.delayed(Duration(seconds: 2 + i * 2));
      }
    }
    return null;
  }

  Future<void> _success(String id, dynamic no, num total) {
    final s = context.s;
    final c = context.c;
    celebrate(context);
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true, // above the floating bottom bar
      isDismissible: false,
      enableDrag: false,
      builder: (d) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            RingBurst(
             color: c.success,
             child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(color: c.success.withValues(alpha: .14), shape: BoxShape.circle),
                child: Icon(LucideIcons.check, size: 40, color: c.success),
              ),
             ),
            ),
            const SizedBox(height: 16),
            Text(s.booking_done, textAlign: TextAlign.center, style: context.t.body(size: 18, weight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('${s.booking_id}: #$no  ·  ${inr(total)}', style: context.t.body(color: c.text2)),
            const SizedBox(height: 22),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(d);
                    context.go('/home');
                  },
                  child: Text(s.go_home),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(d);
                    context.push('/booking/$id');
                  },
                  child: Text(s.view_booking),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _CartLineCard extends ConsumerStatefulWidget {
  const _CartLineCard(this.l);
  final CartLine l;
  @override
  ConsumerState<_CartLineCard> createState() => _CartLineCardState();
}

class _CartLineCardState extends ConsumerState<_CartLineCard> {
  bool busy = false;

  Future<void> _set(int q, {String? note}) async {
    setState(() => busy = true);
    try {
      await ref.read(cartProvider.notifier).setQty(widget.l.productId, q, note: note ?? widget.l.note);
    } catch (e) {
      if (mounted) toast(context, apiError(context, e, code: widget.l.code, n: widget.l.minQty), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _editNote() async {
    final ctl = TextEditingController(text: widget.l.note ?? '');
    final s = context.s;
    final r = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(s.item_note),
        content: TextField(controller: ctl, autofocus: true, maxLength: 200, maxLines: 3),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: Text(s.cancel)),
          FilledButton(onPressed: () => Navigator.pop(d, ctl.text.trim()), child: Text(s.save)),
        ],
      ),
    );
    if (r != null) await ref.read(apiProvider).cartNote(widget.l.productId, r).then((_) => ref.read(cartProvider.notifier).reload());
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.l;
    final c = context.c;
    final s = context.s;
    final lang = ref.watch(langProvider);
    return Opacity(
      opacity: busy ? .6 : 1,
      child: KCard(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        onTap: () => context.push('/product/${l.productId}'),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TileImage(l.thumbUrl, size: 72),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.name(lang).toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.productName),
                const SizedBox(height: 5),
                Row(children: [
                  CodeBadge(l.code),
                  const SizedBox(width: 8),
                  Text(inr(l.price), style: context.t.body(size: 13, weight: FontWeight.w600, color: c.text2)),
                ]),
                if (!l.inStock)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(s.out_of_stock, style: context.t.body(size: 12, weight: FontWeight.w700, color: c.danger)),
                  ),
              ]),
            ),
            IconButton(
              tooltip: s.remove,
              onPressed: busy
                  ? null
                  : () async {
                      if (await confirm(context, '${s.remove}?', body: '#${l.code} · ${l.name(lang).toUpperCase()}', danger: true, yes: s.remove)) {
                        await _set(0);
                      }
                    },
              icon: Icon(LucideIcons.trash2, size: 19, color: c.danger),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            QtyStepper(compact: true, value: l.qty, min: l.minQty < 1 ? 1 : l.minQty, step: l.step < 1 ? 1 : l.step, onChanged: (v) => _set(v)),
            const SizedBox(width: 4),
            // the note gives way (ellipsis); the line total always shows in full
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _editNote,
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                  icon: Icon((l.note ?? '').isEmpty ? LucideIcons.notebookPen : LucideIcons.stickyNote, size: 16),
                  label: Text((l.note ?? '').isEmpty ? s.item_note : l.note!, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Text(inr(l.lineTotal), style: context.t.price),
          ]),
        ]),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.m, {this.coupon});
  final CartSummary m;
  final String? coupon;
  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    String? couponMsg;
    if (coupon != null && m.couponError != null) {
      final e = m.couponError!;
      couponMsg = e.contains('too_many') ? s.too_many_tries : e.contains('used') ? s.coupon_used : (e.contains('min') ? s.coupon_min : s.coupon_invalid);
    }
    return KCard(
      child: Column(children: [
        InfoRow(s.items, '${m.items}'),
        InfoRow(s.subtotal, inr(m.subtotal)),
        if (m.couponDiscount > 0) InfoRow(s.coupon_discount, '- ${inr(m.couponDiscount)}', valueColor: c.success),
        if (couponMsg != null)
          Align(alignment: Alignment.centerLeft, child: Text(couponMsg, style: context.t.body(size: 12.5, color: c.danger))),
        Divider(color: c.line, height: 18),
        InfoRow(s.total_amount, inr(m.total), bold: true, valueColor: c.accent),
        if (m.saved > 0)
          Shine(radius: Radii.smallBtn, strength: .5, every: const Duration(milliseconds: 4200), child: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: c.success.withValues(alpha: .12), borderRadius: BorderRadius.circular(Radii.smallBtn)),
            child: Row(children: [
              Bump(value: m.saved.round(), child: Icon(LucideIcons.badgePercent, size: 18, color: c.success)),
              const SizedBox(width: 8),
              Expanded(child: Text(s.you_saved(inr(m.saved)), style: context.t.body(size: 13, weight: FontWeight.w600, color: c.success))),
              Icon(LucideIcons.sparkles, size: 16, color: c.success),
            ]),
          )),
      ]),
    );
  }
}
