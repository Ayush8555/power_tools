import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/models.dart';
import '../../core/env.dart';
import '../../core/state/providers.dart';
import '../../core/theme/theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/graphics.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/product_card.dart';

final productProvider = StreamProvider.autoDispose.family<Product?, String>((ref, id) async* {
  final known = Product.seen[id];
  if (known != null) yield known;
  try {
    yield await ref.read(apiProvider).detail(id);
  } catch (e) {
    if (known == null) rethrow; // with the list details on screen a failed refresh stays quiet
  }
});

/// Product detail (PRD 6.7).
class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  int img = 0;
  int? qty;
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.c;
    final lang = ref.watch(langProvider);
    final async = ref.watch(productProvider(widget.id));
    final cart = ref.watch(cartCountProvider);
    return Scaffold(
      appBar: KAppBar(title: async.value?.code == null ? '' : '#${async.value!.code}', actions: [
        if (async.value != null)
          BarIcon(
            icon: LucideIcons.share2,
            label: s.share,
            onTap: () {
              final p = async.value!;
              SharePlus.instance.share(ShareParams(text: '${p.name('en')}\n${s.code}: ${p.code}\n${Env.brand}'));
            },
          ),
        BarIcon(icon: LucideIcons.shoppingCart, label: s.nav_cart, badge: cart, onTap: () => context.go('/cart')),
      ]),
      body: async.when(
        loading: () => const Padding(padding: EdgeInsets.all(16), child: ProductRowSkeleton(count: 2)),
        error: (_, _) => ErrorRetry(onRetry: () => ref.invalidate(productProvider(widget.id))),
        data: (p) {
          if (p == null) return EmptyState(art: Art.noData(context), title: s.not_available);
          final images = p.images.isNotEmpty ? p.images : [if (p.imageUrl != null) p.imageUrl!];
          final inCart = ref.watch(cartProvider.select((v) => v.value?.where((l) => l.productId == p.id).firstOrNull?.qty ?? 0));
          final q = qty ?? (inCart > 0 ? inCart : p.firstQty);
          final specs = p.specs(lang).trim();
          return Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
                // gallery
                Container(
                  color: c.tile,
                  // phones: the usual 1.1 : 1 picture; a laptop's wide, short window: at most 55% of its height, so the name
                  // and price stay in view (phones never reach the cap)
                  child: SizedBox(
                    height: math.min(MediaQuery.sizeOf(context).width / 1.1, MediaQuery.sizeOf(context).height * .55),
                    child: Stack(children: [
                      Positioned.fill(child: StudioBackdrop(base: c.tile)),
                      PageView.builder(
                        itemCount: images.isEmpty ? 1 : images.length,
                        onPageChanged: (v) => setState(() => img = v),
                        itemBuilder: (_, i) => GestureDetector(
                          onTap: images.isEmpty ? null : () => _zoom(context, images, i),
                          child: Hero(
                            tag: 'img-${p.id}-$i',
                            child: TileImage(images.isEmpty ? null : images[i], radius: 0, padding: 24, memWidth: 1000),
                          ),
                        ),
                      ),
                      if (images.length > 1)
                        Positioned(
                          bottom: 10,
                          left: 0,
                          right: 0,
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            for (var k = 0; k < images.length; k++)
                              Container(
                                margin: const EdgeInsets.symmetric(horizontal: 3),
                                width: k == img ? 16 : 6,
                                height: 6,
                                decoration: BoxDecoration(color: k == img ? c.primary : c.surface3, borderRadius: BorderRadius.circular(3)),
                              ),
                          ]),
                        ),
                      if (!p.inStock)
                        Positioned(
                          left: 12,
                          top: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: c.danger, borderRadius: BorderRadius.circular(Radii.smallBtn)),
                            child: Text(s.out_of_stock, style: context.t.body(size: 12, weight: FontWeight.w700, color: const Color(0xFFFFFFFF))),
                          ),
                        ),
                    ]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.side, 16, Gap.side, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.name(lang).toUpperCase(), style: context.t.productName.copyWith(fontSize: 17)),
                    const SizedBox(height: 10),
                    Row(children: [
                      CodeBadge(p.code),
                      const SizedBox(width: 10),
                      if (p.brand != null) Text(p.brand!, style: context.t.label),
                      const Spacer(),
                      Icon(p.inStock ? LucideIcons.circleCheck : LucideIcons.circleX, size: 16, color: p.inStock ? c.success : c.danger),
                      const SizedBox(width: 4),
                      Text(p.inStock ? s.in_stock : s.out_of_stock,
                          style: context.t.body(size: 13, weight: FontWeight.w600, color: p.inStock ? c.success : c.danger)),
                    ]),
                    const SizedBox(height: 14),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(inrSpaced(p.price), style: context.t.price.copyWith(fontSize: 24)),
                      if (p.mrp != null && p.mrp! > p.price) ...[
                        const SizedBox(width: 10),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text('${s.mrp} ${inr(p.mrp)}',
                              style: context.t.body(color: c.muted).copyWith(decoration: TextDecoration.lineThrough)),
                        ),
                      ],
                    ]),
                    const SizedBox(height: 14),
                    KCard(
                      child: Column(children: [
                        if (p.pcsPerCtn != null) InfoRow(s.pcs_ctn, '${p.pcsPerCtn}'),
                        if (p.minQty > 1) InfoRow(s.qty, s.min_qty(p.minQty)),
                        if (p.step > 1) InfoRow('', s.step_qty(p.step)),
                        if (p.warrantyMonths != null && p.warrantyMonths! > 0) InfoRow(s.warranty, s.warranty_months(p.warrantyMonths!)),
                        InfoRow(s.code, p.code),
                      ]),
                    ),
                    if (specs.isNotEmpty) ...[
                      SectionHeader(title: s.specs, padding: const EdgeInsets.only(top: 20, bottom: 8)),
                      KCard(child: _Specs(specs)),
                    ],
                    if (p.hasSpares) ...[
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () => context.push('/product/${p.id}/spares', extra: p.name(lang)),
                        icon: const Icon(LucideIcons.cog, size: 18),
                        label: Text(s.buy_spares),
                      ),
                    ],
                  ]),
                ),
              ]),
            ),
            // bottom bar: qty + add / notify
            Container(
              decoration: BoxDecoration(color: c.surface, border: Border(top: BorderSide(color: c.line))),
              padding: EdgeInsets.fromLTRB(Gap.side, 10, Gap.side, 10 + MediaQuery.paddingOf(context).bottom),
              child: p.inStock
                  ? Row(children: [
                      QtyStepper(value: q, min: p.firstQty, step: p.step < 1 ? 1 : p.step, onChanged: (v) => setState(() => qty = v)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: FilledButton(
                            onPressed: busy ? null : (inCart == q ? () => context.go('/cart') : () => _add(p, q)),
                            child: busy
                                ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: c.onPrimary))
                                : Text(inCart > 0 ? (inCart == q ? '${s.nav_cart} · $inCart' : s.update_cart) : '${s.add_to_cart} · ${inr(p.price * q)}',
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      ),
                    ])
                  : Row(children: [
                      Expanded(child: Text(s.out_of_stock, style: context.t.body(weight: FontWeight.w700, color: c.danger))),
                      NotifyButton(p),
                    ]),
            ),
          ]);
        },
      ),
    );
  }

  Future<void> _add(Product p, int q) async {
    setState(() => busy = true);
    try {
      await ref.read(cartProvider.notifier).setQty(p.id, q);
      if (!mounted) return;
      // the photo jumps from the gallery into the cart
      final mq = MediaQuery.of(context);
      flyToCart(context, child: TileImage(p.thumbUrl, radius: 0, padding: 6), from: Offset(mq.size.width / 2, mq.padding.top + 190));
      popAt(context, at: Offset(mq.size.width * .72, mq.size.height - 60 - mq.padding.bottom));
      toast(context, context.s.added_to_cart);
    } catch (e) {
      if (mounted) toast(context, apiError(context, e, code: p.code, n: p.minQty), error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _zoom(BuildContext context, List<String> images, int start) {
    Navigator.of(context).push(PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black,
      pageBuilder: (_, _, _) => _ZoomGallery(images: images, start: start, productId: widget.id),
    ));
  }
}

/// "Key: value" lines become a two-column list; anything else stays as text.
class _Specs extends StatelessWidget {
  const _Specs(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    return Column(
      children: [
        for (final l in lines)
          if (l.contains(':'))
            InfoRow(l.substring(0, l.indexOf(':')).trim(), l.substring(l.indexOf(':') + 1).trim())
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('•  ', style: context.t.body(color: context.c.accent)),
                Expanded(child: Text(l, style: context.t.body())),
              ]),
            ),
      ],
    );
  }
}

class _ZoomGallery extends StatefulWidget {
  const _ZoomGallery({required this.images, required this.start, required this.productId});
  final List<String> images;
  final int start;
  final String productId;
  @override
  State<_ZoomGallery> createState() => _ZoomGalleryState();
}

class _ZoomGalleryState extends State<_ZoomGallery> {
  late final ctl = PageController(initialPage: widget.start);
  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        PageView.builder(
          controller: ctl,
          itemCount: widget.images.length,
          itemBuilder: (_, i) => InteractiveViewer(
            maxScale: 5,
            child: Center(
              child: Hero(
                tag: 'img-${widget.productId}-$i',
                child: TileImage(widget.images[i], radius: 0, padding: 0, memWidth: 1600),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: IconButton.filled(
              tooltip: context.s.close,
              onPressed: () => Navigator.pop(context),
              icon: const Icon(LucideIcons.x),
            ),
          ),
        ),
      ]),
    );
  }
}
