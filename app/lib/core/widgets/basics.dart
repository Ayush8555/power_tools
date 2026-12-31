
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shimmer/shimmer.dart';

import '../../l10n/app_localizations.dart';
import '../data/media.dart';
import '../data/net.dart';
import '../state/providers.dart';
import '../theme/theme.dart';
import '../theme/tokens.dart';
import 'motion.dart';
import 'scenes.dart';

extension L10nX on BuildContext {
  S get s => S.of(this);
}

/// App bar (PRD 6.0): 56 dp, primary, back arrow or menu, UPPERCASE title, icons in onPrimary circles.
class KAppBar extends StatelessWidget implements PreferredSizeWidget {
  const KAppBar({super.key, required this.title, this.actions = const [], this.leading, this.bottom});
  final String title;
  final List<Widget> actions;
  final Widget? leading;
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize => Size.fromHeight(56 + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final canPop = context.canPop();
    // web: a page opened straight from a link has nothing to go back to, so it gets a way Home instead
    final home = !canPop && kIsWeb && leading == null && !_tabRoots.contains(_where(context));
    return AppBar(
      leading: leading ??
          (canPop
              ? IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const Icon(LucideIcons.arrowLeft, size: 22),
                  onPressed: () => context.pop())
              : home
                  ? IconButton(tooltip: context.s.nav_home, icon: const Icon(LucideIcons.house, size: 22), onPressed: () => context.go('/home'))
                  : null),
      automaticallyImplyLeading: false,
      titleSpacing: canPop || home || leading != null ? 0 : Gap.l,
      title: Text(headingCase(context, title), maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [...actions, const SizedBox(width: 8)],
      bottom: bottom,
    );
  }
}

const _tabRoots = {'/home', '/products', '/bookings', '/cart', '/pending'};
String? _where(BuildContext context) {
  try {
    return GoRouterState.of(context).matchedLocation;
  } catch (_) {
    return null;
  }
}

/// 34 dp circle in onPrimary with a primary icon (QR, search, cart, bell), 44 dp tap area.
class BarIcon extends StatelessWidget {
  const BarIcon({super.key, required this.icon, required this.onTap, this.badge = 0, this.dot = false, required this.label});
  final IconData icon;
  final VoidCallback onTap;
  final int badge;
  final bool dot;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: label,
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Center(
            child: Stack(clipBehavior: Clip.none, children: [
              _maybeTarget(
                icon == LucideIcons.shoppingCart,
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: c.onPrimary, shape: BoxShape.circle),
                  child: Icon(icon, size: 17, color: c.primary),
                ),
              ),
              if (badge > 0) Positioned(right: -4, top: -4, child: Bump(value: badge, child: CountBadge(badge))),
              if (dot && badge == 0)
                Positioned(
                    right: 1,
                    top: 1,
                    child: Container(
                        width: 9, height: 9, decoration: BoxDecoration(color: c.accentStrong, shape: BoxShape.circle, border: Border.all(color: c.onPrimary, width: 1.5)))),
            ]),
          ),
        ),
      ),
    );
  }
}

class CountBadge extends StatelessWidget {
  const CountBadge(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(color: c.accentStrong, borderRadius: BorderRadius.circular(9)),
      alignment: Alignment.center,
      child: Text(n > 99 ? '99+' : '$n',
          style: const TextStyle(fontFamily: 'Plex', fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFFFFFFFF), height: 1.1)),
    );
  }
}

/// "#00001" — JetBrains Mono inside a surface2 badge. Long-press copies the code.
class CodeBadge extends StatelessWidget {
  const CodeBadge(this.code, {super.key, this.onTile = false});
  final String code;
  final bool onTile;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return GestureDetector(
      onLongPress: () {
        Clipboard.setData(ClipboardData(text: code));
        HapticFeedback.selectionClick();
        toast(context, context.s.copied);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: onTile ? c.surface : c.surface2,
          borderRadius: BorderRadius.circular(Radii.smallBtn),
          border: onTile ? Border.all(color: c.line) : null,
        ),
        child: Text('#$code', style: context.t.code),
      ),
    );
  }
}

/// Network/storage image on the tile colour, contained, cached thumbnails.
class TileImage extends StatelessWidget {
  const TileImage(this.path, {super.key, this.size, this.radius = Radii.card, this.padding = 6, this.fit = BoxFit.contain, this.memWidth = 300});
  final String? path;
  final double? size;
  final double radius;
  final double padding;
  final BoxFit fit;
  final int memWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final url = mediaUrl(path);
    final local = path == null ? null : localMedia?.call(path!);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.tile, borderRadius: BorderRadius.circular(radius)),
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.all(padding),
      child: local != null
          ? Image(image: local, fit: fit)
          : url == null
          ? Icon(LucideIcons.wrench, color: c.muted, size: 26)
          : CachedNetworkImage(
              imageUrl: url,
              fit: fit,
              memCacheWidth: memWidth,
              fadeInDuration: const Duration(milliseconds: 120),
              placeholder: (_, _) => const SizedBox.shrink(),
              errorWidget: (_, _, _) => Icon(LucideIcons.imageOff, color: c.muted, size: 22),
            ),
    );
  }
}

/// Shimmer between surface2 and surface3 (PRD 2.5).
class Skeleton extends StatelessWidget {
  const Skeleton({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Shimmer.fromColors(baseColor: c.surface2, highlightColor: c.surface3, period: const Duration(milliseconds: 1100), child: child);
  }
}

class Bone extends StatelessWidget {
  const Bone({super.key, this.w, this.h = 12, this.r = 6});
  final double? w;
  final double h;
  final double r;
  @override
  Widget build(BuildContext context) =>
      Container(width: w, height: h, decoration: BoxDecoration(color: context.c.surface2, borderRadius: BorderRadius.circular(r)));
}

/// The QR scan button shows on phones only; the web version (laptop) has no scanner.
const canScan = !kIsWeb;

/// Skeleton shaped like the product list card.
class ProductRowSkeleton extends StatelessWidget {
  const ProductRowSkeleton({super.key, this.count = 6});
  final int count;
  @override
  Widget build(BuildContext context) {
    // never taller than the space it is given: a small phone shows fewer rows instead of overflowing while loading
    return Skeleton(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        primary: false,
        child: Column(
          children: List.generate(
            count,
            (_) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: context.c.surface, borderRadius: BorderRadius.circular(Radii.card)),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Bone(w: 96, h: 96, r: 10),
                SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Bone(h: 13), SizedBox(height: 6), Bone(w: 110, h: 13), SizedBox(height: 10), Bone(w: 70), SizedBox(height: 6),
                    Bone(w: 60), SizedBox(height: 10), Bone(w: 80, h: 16),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Section heading ("CATEGORIES" + "See all").
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.onAll, this.padding = const EdgeInsets.fromLTRB(Gap.side, Gap.xxl, Gap.side, Gap.m)});
  final String title;
  final VoidCallback? onAll;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text(headingCase(context, title), style: context.t.section)),
        if (onAll != null)
          InkWell(
            onTap: onAll,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Text(context.s.view_all, style: context.t.body(size: 14, weight: FontWeight.w600, color: context.c.text)),
            ),
          ),
      ]),
    );
  }
}

/// Empty / error state: illustration + one line + action (PRD 6.0). Never raw error text.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.art, required this.title, this.subtitle, this.action, this.onAction});
  final Widget art;
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Appear(offset: 22, child: SizedBox(width: 168, height: 140, child: art)),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: context.t.body(size: 17, weight: FontWeight.w700)),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!, textAlign: TextAlign.center, style: context.t.body(color: context.c.text2)),
          ],
          if (action != null) ...[
            const SizedBox(height: 20),
            FilledButton(onPressed: onAction, child: Text(action!)),
          ],
        ]),
      ),
    );
  }
}

/// Error with a Retry button.
class ErrorRetry extends ConsumerWidget {
  const ErrorRetry({super.key, required this.onRetry, this.offline = false});
  final VoidCallback onRetry;
  final bool offline;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // say why: no internet, a line too slow to answer, or something else
    final noNet = offline || !(ref.watch(onlineProvider).value ?? true);
    return EmptyState(
      art: Art.offline(context),
      title: noNet ? context.s.offline : lineWasSlow ? context.s.slow_net : context.s.error_generic,
      action: context.s.retry,
      onAction: onRetry,
    );
  }
}

/// Small token-coloured illustrations for empty states (light and dark come from the tokens).
/// The moving pictures on empty and waiting screens (see scenes.dart).
abstract final class Art {
  static Widget emptyCart(BuildContext context) => Scene.cart();
  static Widget noData(BuildContext context) => Scene.search();
  static Widget clock(BuildContext context) => Scene.clock();
  static Widget offline(BuildContext context) => Scene.offline();
  static Widget bell(BuildContext context) => Scene.bell();
  static Widget box(BuildContext context) => Scene.box();
  static Widget clipboard(BuildContext context) => Scene.clipboard();
}

void toast(BuildContext context, String msg, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: error ? context.c.danger : null,
    duration: const Duration(seconds: 2),
  ));
}

/// Yes / No confirm dialog.
Future<bool> confirm(BuildContext context, String title, {String? body, String? yes, bool danger = false}) async {
  final c = context.c;
  final r = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(context.s.no, style: TextStyle(color: c.text2))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: c.onPrimary) : null,
          onPressed: () => Navigator.pop(d, true),
          child: Text(yes ?? context.s.yes),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Card container used across screens: surface, radius 10, 1 px line.
class KCard extends StatelessWidget {
  const KCard({super.key, required this.child, this.padding = const EdgeInsets.all(12), this.onTap, this.margin});
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets? margin;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final card = Material(
      color: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card), side: BorderSide(color: c.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
    return Padding(padding: margin ?? EdgeInsets.zero, child: onTap == null ? card : Pressable(child: card));
  }
}

/// Label: value row used in details.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.bold = false, this.valueColor});
  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 5, child: Text(label, style: context.t.body(color: context.c.text2))),
        const SizedBox(width: 12),
        Expanded(
          flex: 6,
          child: Text(value,
              textAlign: TextAlign.right,
              style: context.t.body(weight: bold ? FontWeight.w700 : FontWeight.w500, color: valueColor, size: bold ? 16 : 14)),
        ),
      ]),
    );
  }
}

/// Status chip with tick (bookings).
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final (label, color) = switch (status) {
      'pending' => (s.st_pending, c.warning),
      'confirmed' => (s.st_confirmed, c.info),
      'packed' => (s.st_packed, c.info),
      'dispatched' => (s.st_dispatched, c.info),
      'completed' => (s.st_completed, c.success),
      _ => (s.st_cancelled, c.danger),
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _Rock(
        on: status == 'dispatched',
        child: Icon(
            switch (status) {
              'pending' => LucideIcons.clock,
              'packed' => LucideIcons.package,
              'dispatched' => LucideIcons.truck,
              'completed' => LucideIcons.badgeCheck,
              'cancelled' => LucideIcons.circleX,
              _ => LucideIcons.circleCheck,
            },
            size: 16,
            color: color),
      ),
      const SizedBox(width: 5),
      Flexible(child: Text(label, style: context.t.body(size: 13, weight: FontWeight.w700, color: color))),
    ]);
  }
}

/// Rocks its child a little, as a truck on the road.
class _Rock extends StatefulWidget {
  const _Rock({required this.on, required this.child});
  final bool on;
  final Widget child;
  @override
  State<_Rock> createState() => _RockState();
}

class _RockState extends State<_Rock> with SingleTickerProviderStateMixin {
  AnimationController? a;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.on && !still && a == null) a = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true, count: 8);
  }

  @override
  void dispose() {
    a?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = this.a;
    if (a == null) return widget.child;
    return AnimatedBuilder(
      animation: a,
      builder: (_, child) => Transform.translate(offset: Offset(1.5 * a.value, -1.2 * (a.value - .5).abs()), child: child),
      child: widget.child,
    );
  }
}

Widget _maybeTarget(bool cart, Widget child) => cart ? CartTarget(child: child) : child;
