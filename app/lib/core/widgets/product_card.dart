import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/models.dart';
import '../state/providers.dart';
import '../theme/theme.dart';
import '../theme/tokens.dart';
import '../util/format.dart';
import 'basics.dart';
import 'motion.dart';

/// Product list card (PRD 6.11): image left, name, code badge, Pcs/CTN, price, Buy Spares + Add.
class ProductCard extends ConsumerWidget {
  const ProductCard(this.p, {super.key, this.showSpares = true});
  final Product p;
  final bool showSpares;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final lang = ref.watch(langProvider);
    final inCart = ref.watch(cartProvider.select((v) => v.value?.where((l) => l.productId == p.id).firstOrNull?.qty ?? 0));
    return KCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      onTap: () => context.push('/product/${p.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              TileImage(p.thumbUrl, size: 96),
              if (!p.inStock)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    decoration: BoxDecoration(
                      color: c.primary.withValues(alpha: .82),
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(Radii.card)),
                    ),
                    child: Text(
                      context.s.out_of_stock,
                      textAlign: TextAlign.center,
                      style: context.t.body(size: 10.5, weight: FontWeight.w700, color: c.onPrimary),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name(lang).toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.productName),
                const SizedBox(height: 6),
                Row(
                  children: [
                    CodeBadge(p.code),
                    if (p.pcsPerCtn != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text('${context.s.pcs_ctn} ${p.pcsPerCtn}', style: context.t.label, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(inrSpaced(p.price), style: context.t.price),
                    if (p.mrp != null && p.mrp! > p.price) ...[
                      const SizedBox(width: 6),
                      Text(
                        inr(p.mrp),
                        style: context.t.body(size: 12, color: c.muted).copyWith(decoration: TextDecoration.lineThrough),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (showSpares && p.hasSpares)
                        SmallButton(
                          label: context.s.buy_spares,
                          outlined: true,
                          onTap: () => context.push('/product/${p.id}/spares', extra: p.name(lang)),
                        ),
                      if (p.inStock)
                        inCart > 0
                            ? InCartPill(qty: inCart, onTap: () => showAddSheet(context, p))
                            : SmallButton(label: context.s.add, icon: LucideIcons.plus, onTap: () => quickAdd(context, ref, p))
                      else
                        NotifyButton(p),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Vertical card for horizontal home rows (as in the reference home design).
class HomeProductCard extends ConsumerWidget {
  const HomeProductCard(this.p, {super.key});
  final Product p;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final lang = ref.watch(langProvider);
    return SizedBox(
      width: 146,
      child: KCard(
        padding: const EdgeInsets.all(8),
        onTap: () => context.push('/product/${p.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(aspectRatio: 1, child: TileImage(p.thumbUrl)),
            const SizedBox(height: 8),
            SizedBox(
              height: 33,
              child: Text(p.name(lang).toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.productName),
            ),
            const SizedBox(height: 6),
            CodeBadge(p.code),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: Text(inrSpaced(p.price), style: context.t.price, maxLines: 1)),
                if (p.inStock)
                  Semantics(
                    button: true,
                    label: context.s.add,
                    child: InkResponse(
                      onTap: () => quickAdd(context, ref, p),
                      radius: 22,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(Radii.iconBtn)),
                        child: Icon(LucideIcons.plus, size: 18, color: c.onPrimary),
                      ),
                    ),
                  )
                else
                  Text(
                    context.s.out_of_stock,
                    style: context.t.body(size: 11, weight: FontWeight.w600, color: c.danger),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class SmallButton extends StatelessWidget {
  const SmallButton({super.key, required this.label, required this.onTap, this.outlined = false, this.icon});
  final String label;
  final VoidCallback? onTap;
  final bool outlined;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = outlined ? c.text : c.onPrimary;
    return Material(
      color: outlined ? Colors.transparent : c.primary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.smallBtn),
        side: outlined ? BorderSide(color: c.primary2) : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.smallBtn),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 34, minWidth: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 4)],
                Text(
                  label,
                  style: context.t.body(size: 13, weight: FontWeight.w700, color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class InCartPill extends StatelessWidget {
  const InCartPill({super.key, required this.qty, required this.onTap});
  final int qty;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.surface2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.smallBtn),
        side: BorderSide(color: c.primary),
      ),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 34),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.shoppingCart, size: 15, color: c.text),
                const SizedBox(width: 6),
                Text('$qty ${context.s.pcs}', style: context.t.body(size: 13, weight: FontWeight.w700)),
                const SizedBox(width: 4),
                Icon(LucideIcons.pencil, size: 13, color: c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class NotifyButton extends ConsumerStatefulWidget {
  const NotifyButton(this.p, {super.key});
  final Product p;
  @override
  ConsumerState<NotifyButton> createState() => _NotifyButtonState();
}

class _NotifyButtonState extends ConsumerState<NotifyButton> {
  late bool done = widget.p.alertSet;
  @override
  Widget build(BuildContext context) {
    final set = done || (ref.watch(stockAlertsProvider).value?.contains(widget.p.id) ?? false);
    if (set) {
      // a status, not a button: "Alert on" with a ringing bell
      return Semantics(
        label: context.s.notify_on,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.bellRing, size: 15, color: context.c.success),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                context.s.notify_on,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.t.body(size: 12.5, weight: FontWeight.w600, color: context.c.success),
              ),
            ),
          ],
        ),
      );
    }
    return SmallButton(
      label: context.s.notify_me,
      icon: LucideIcons.bell,
      outlined: true,
      onTap: () async {
        try {
          await ref.read(apiProvider).notifyMe(widget.p.id);
          ref.read(stockAlertsProvider.notifier).added(widget.p.id);
          if (context.mounted) popAt(context);
          setState(() => done = true);
          if (context.mounted) toast(context, context.s.notify_set);
        } catch (_) {
          if (context.mounted) toast(context, context.s.error_generic, error: true);
        }
      },
    );
  }
}

/// One tap Add: puts the first valid quantity in the cart; a second tap opens the sheet.
Future<void> quickAdd(BuildContext context, WidgetRef ref, Product p) async {
  final s = context.s;
  HapticFeedback.lightImpact();
  try {
    await ref.read(cartProvider.notifier).setQty(p.id, p.firstQty);
    if (!context.mounted) return;
    popAt(context);
    flyToCart(context, child: TileImage(p.thumbUrl, radius: 0, padding: 6));
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: Text('${s.added_to_cart} · ${p.firstQty} ${s.pcs}'),
        duration: const Duration(seconds: 2),
        persist: false, // with an action Flutter keeps it on screen otherwise, covering the Add to Cart bar
        action: SnackBarAction(label: s.qty, onPressed: () => showAddSheet(context, p)),
      ),
    );
  } catch (e) {
    if (context.mounted) toast(context, apiError(context, e, code: p.code), error: true);
  }
}

/// Turns server error codes into friendly lines. Never shows raw text.
String apiError(BuildContext context, Object e, {String code = '', int n = 0}) {
  final s = context.s;
  final m = e.toString();
  if (m.contains('TimeoutException')) return s.slow_net;
  if (m.contains('SocketException') || m.contains('Failed host lookup') || m.contains('ClientException')) return s.offline;
  // server errors look like "min_qty:00001:5", "not_enough_stock:00001"
  final x = RegExp(r'(item_unavailable|min_qty|not_enough_stock|min_order_value):([^:\s",}]+)(?::(\d+))?').firstMatch(m);
  final c = x?.group(2) ?? code;
  final k = int.tryParse(x?.group(3) ?? '') ?? n;
  if (m.contains('too_many')) return s.too_many;
  if (m.contains('min_order_value')) return s.min_order(inr(num.tryParse(c) ?? 0));
  if (m.contains('min_qty')) return s.min_qty_error(c, k);
  if (m.contains('not_enough_stock') || m.contains('out_of_stock')) return s.not_enough_stock(c);
  if (m.contains('unavailable') || m.contains('not_available')) return s.item_unavailable(c);
  return s.error_generic;
}

/// Quantity sheet: stepper honouring minimum and steps, item note, Add / Update.
Future<void> showAddSheet(BuildContext context, Product p) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _AddSheet(p),
    ),
  );
}

class _AddSheet extends ConsumerStatefulWidget {
  const _AddSheet(this.p);
  final Product p;
  @override
  ConsumerState<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends ConsumerState<_AddSheet> {
  late int qty;
  late int initial;
  final note = TextEditingController();
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final lines = ref.read(cartProvider).value ?? const <CartLine>[];
    final line = lines.where((l) => l.productId == widget.p.id).firstOrNull;
    initial = line?.qty ?? 0;
    qty = initial > 0 ? initial : widget.p.firstQty;
    note.text = line?.note ?? '';
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final s = context.s;
    final c = context.c;
    final lang = ref.watch(langProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.side, 0, Gap.side, Gap.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TileImage(p.thumbUrl, size: 64),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name(lang).toUpperCase(), maxLines: 2, style: context.t.productName),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          CodeBadge(p.code),
                          const SizedBox(width: 8),
                          Text(inrSpaced(p.price), style: context.t.price),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.qty, style: context.t.body(weight: FontWeight.w600)),
                      if (p.minQty > 1) Text(s.min_qty(p.minQty), style: context.t.label),
                      if (p.step > 1) Text(s.step_qty(p.step), style: context.t.label),
                    ],
                  ),
                ),
                QtyStepper(value: qty, min: p.firstQty, step: p.step < 1 ? 1 : p.step, onChanged: (v) => setState(() => qty = v)),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: note,
              maxLength: 200,
              decoration: InputDecoration(labelText: s.item_note, counterText: ''),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text('${s.total_amount}: ', style: context.t.body(color: c.text2)),
                Text(inr(p.price * qty), style: context.t.price),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (initial > 0) ...[
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => _save(0),
                    icon: Icon(LucideIcons.trash2, size: 18, color: c.danger),
                    label: Text(s.remove, style: TextStyle(color: c.danger)),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: busy ? null : () => _save(qty),
                    child: busy
                        ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: c.onPrimary))
                        : Text(initial > 0 ? s.update_cart : s.add_to_cart),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save(int q) async {
    setState(() => busy = true);
    try {
      await ref.read(cartProvider.notifier).setQty(widget.p.id, q, note: note.text.trim().isEmpty ? null : note.text.trim());
      if (!mounted) return;
      if (q > 0) {
        popAt(context);
        // from the sheet's top, where the picture was
        final box = context.findRenderObject() as RenderBox?;
        flyToCart(context,
            child: TileImage(widget.p.thumbUrl, radius: 0, padding: 6),
            from: box != null && box.attached ? box.localToGlobal(Offset(box.size.width / 2, 60)) : null);
      }
      Navigator.pop(context);
      toast(context, q == 0 ? context.s.remove : context.s.added_to_cart);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, apiError(context, e, code: widget.p.code, n: widget.p.minQty), error: true);
      }
    }
  }
}

/// − qty + ; long-press on +/- repeats; the number can be typed.
class QtyStepper extends StatefulWidget {
  const QtyStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.step = 1,
    this.max = 99999,
    this.compact = false,
  });
  final int value, min, step, max;
  final bool compact;
  final ValueChanged<int> onChanged;
  @override
  State<QtyStepper> createState() => _QtyStepperState();
}

class _QtyStepperState extends State<QtyStepper> {
  late final ctl = TextEditingController(text: '${widget.value}');
  final focus = FocusNode();

  @override
  void didUpdateWidget(covariant QtyStepper old) {
    super.didUpdateWidget(old);
    if (!focus.hasFocus && ctl.text != '${widget.value}') ctl.text = '${widget.value}';
  }

  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      if (!focus.hasFocus) _commit(ctl.text);
    });
  }

  @override
  void dispose() {
    ctl.dispose();
    focus.dispose();
    super.dispose();
  }

  int _snap(int v) {
    if (v < widget.min) v = widget.min;
    if (widget.step > 1) v = ((v + widget.step - 1) ~/ widget.step) * widget.step;
    return v > widget.max ? widget.max : v;
  }

  void _commit(String t) {
    final v = _snap(int.tryParse(t) ?? widget.value);
    ctl.text = '$v';
    if (v != widget.value) widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final h = widget.compact ? 34.0 : 44.0;
    Widget btn(IconData i, int delta, String label) => Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          final v = _snap(widget.value + delta);
          if (delta < 0 && widget.value + delta < widget.min) return;
          widget.onChanged(v);
        },
        child: SizedBox(
          width: h,
          height: h,
          child: Icon(i, size: widget.compact ? 16 : 20, color: c.text),
        ),
      ),
    );
    return Container(
      height: h,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.input),
        border: Border.all(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(LucideIcons.minus, -widget.step, '-'),
          SizedBox(
            width: widget.compact ? 44 : 58,
            child: TextField(
              controller: ctl,
              focusNode: focus,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
              style: context.t.body(size: widget.compact ? 14 : 16, weight: FontWeight.w700),
              onSubmitted: _commit,
              decoration: const InputDecoration(
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          btn(LucideIcons.plus, widget.step, '+'),
        ],
      ),
    );
  }
}

/// Infinite list helper: loads pages of 20 and shows the "Loading more tools" footer.
class PagedProducts extends StatefulWidget {
  const PagedProducts({
    super.key,
    required this.load,
    this.header,
    this.padding = const EdgeInsets.fromLTRB(Gap.side, Gap.m, Gap.side, 96),
    this.empty,
    this.cacheKey,
  });
  final Future<List<Product>> Function(int page) load;

  /// Names this list so its first page shows at once when opened again (then refreshes behind it).
  final String? cacheKey;
  static final _firstPages = <String, List<Product>>{};
  final Widget? header;
  final Widget? empty;
  final EdgeInsets padding;
  @override
  State<PagedProducts> createState() => PagedProductsState();
}

class PagedProductsState extends State<PagedProducts> {
  final items = <Product>[];
  int page = 0;
  bool loading = false, done = false, failed = false, first = true;
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 600) _more();
    });
    final known = widget.cacheKey == null ? null : PagedProducts._firstPages[widget.cacheKey];
    if (known != null) {
      items.addAll(known);
      page = 1;
      done = known.length < 20;
      first = false;
      _refreshFirst();
    } else {
      _more();
    }
  }

  /// Fetches page one again behind the remembered copy; swaps it in if the list was not scrolled further yet.
  Future<void> _refreshFirst() async {
    try {
      final r = await widget.load(0);
      _remember(r);
      if (!mounted || page != 1) return;
      setState(() {
        items
          ..clear()
          ..addAll(r);
        done = r.length < 20;
      });
    } catch (_) {/* keep the remembered page */}
  }

  void _remember(List<Product> r) {
    final k = widget.cacheKey;
    if (k == null) return;
    PagedProducts._firstPages.remove(k);
    PagedProducts._firstPages[k] = r;
    if (PagedProducts._firstPages.length > 40) PagedProducts._firstPages.remove(PagedProducts._firstPages.keys.first);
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
      failed = false;
      first = true;
    });
    await _more();
  }

  Future<void> _more() async {
    if (loading || done) return;
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final r = await widget.load(page);
      if (page == 0) _remember(r);
      if (!mounted) return;
      setState(() {
        items.addAll(r);
        page++;
        done = r.length < 20;
        loading = false;
        first = false;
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
      return ListView(padding: widget.padding, children: [if (widget.header != null) widget.header!, const ProductRowSkeleton()]);
    }
    if (items.isEmpty) {
      return ListView(
        padding: widget.padding,
        children: [
          if (widget.header != null) widget.header!,
          SizedBox(
            height: 360,
            child: widget.empty ?? EmptyState(art: Art.noData(context), title: context.s.no_data),
          ),
        ],
      );
    }
    final extra = (widget.header != null ? 1 : 0);
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView.builder(
        controller: scroll,
        padding: widget.padding,
        itemCount: items.length + extra + 1,
        itemBuilder: (context, i) {
          if (widget.header != null && i == 0) return widget.header!;
          final k = i - extra;
          if (k < items.length) return k < 10 ? Appear(index: k, child: ProductCard(items[k])) : ProductCard(items[k]);
          if (done) return const SizedBox(height: 8);
          if (failed) {
            return Center(child: TextButton(onPressed: _more, child: Text(context.s.retry)));
          }
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 10),
                Text(context.s.loading_more, style: context.t.label),
              ],
            ),
          );
        },
      ),
    );
  }
}
