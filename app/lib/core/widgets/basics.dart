import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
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
    return AppBar(
      leading: leading ??
          (canPop
              ? IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const Icon(LucideIcons.arrowLeft, size: 22),
                  onPressed: () => context.pop())
              : null),
      automaticallyImplyLeading: false,
      titleSpacing: canPop || leading != null ? 0 : Gap.l,
      title: Text(headingCase(context, title), maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [...actions, const SizedBox(width: 8)],
      bottom: bottom,
    );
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
        radius: 24,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: c.onPrimary, shape: BoxShape.circle),
                child: Icon(icon, size: 18, color: c.primary),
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

/// Skeleton shaped like the product list card.
class ProductRowSkeleton extends StatelessWidget {
  const ProductRowSkeleton({super.key, this.count = 6});
  final int count;
  @override
  Widget build(BuildContext context) {
    return Skeleton(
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
abstract final class Art {
  static Widget _paint(BuildContext context, void Function(Canvas, Size, AppColors) f) =>
      CustomPaint(painter: _ArtPainter((cv, s) => f(cv, s, context.c)));

  static Widget emptyCart(BuildContext context) => _paint(context, (cv, s, c) {
        final p = Paint()..color = c.surface3;
        cv.drawOval(Rect.fromCenter(center: Offset(s.width / 2, s.height - 8), width: s.width * .8, height: 12), p..color = c.surface2);
        final body = Path()
          ..moveTo(s.width * .18, s.height * .25)
          ..lineTo(s.width * .82, s.height * .25)
          ..lineTo(s.width * .74, s.height * .62)
          ..lineTo(s.width * .28, s.height * .62)
          ..close();
        cv.drawPath(body, Paint()..color = c.surface3);
        cv.drawLine(Offset(s.width * .06, s.height * .12), Offset(s.width * .2, s.height * .12),
            Paint()..color = c.primary2..strokeWidth = 6..strokeCap = StrokeCap.round);
        cv.drawLine(Offset(s.width * .2, s.height * .12), Offset(s.width * .3, s.height * .7),
            Paint()..color = c.primary2..strokeWidth = 6..strokeCap = StrokeCap.round);
        cv.drawLine(Offset(s.width * .3, s.height * .7), Offset(s.width * .76, s.height * .7),
            Paint()..color = c.primary2..strokeWidth = 6..strokeCap = StrokeCap.round);
        for (final x in [.36, .7]) {
          cv.drawCircle(Offset(s.width * x, s.height * .84), 9, Paint()..color = c.primary);
        }
        cv.drawRRect(RRect.fromLTRBR(s.width * .42, s.height * .33, s.width * .62, s.height * .5, const Radius.circular(4)), Paint()..color = c.accentStrong);
      });

  static Widget noData(BuildContext context) => _paint(context, (cv, s, c) {
        cv.drawOval(Rect.fromCenter(center: Offset(s.width / 2, s.height - 8), width: s.width * .8, height: 12), Paint()..color = c.surface2);
        cv.drawRRect(RRect.fromLTRBR(s.width * .2, s.height * .15, s.width * .7, s.height * .82, const Radius.circular(10)), Paint()..color = c.surface3);
        for (var i = 0; i < 3; i++) {
          cv.drawRRect(RRect.fromLTRBR(s.width * .28, s.height * (.28 + i * .13), s.width * .6, s.height * (.33 + i * .13), const Radius.circular(3)),
              Paint()..color = c.surface);
        }
        cv.drawCircle(Offset(s.width * .68, s.height * .62), s.height * .16, Paint()..color = c.bg..style = PaintingStyle.fill);
        cv.drawCircle(Offset(s.width * .68, s.height * .62), s.height * .16, Paint()..color = c.primary..style = PaintingStyle.stroke..strokeWidth = 7);
        cv.drawLine(Offset(s.width * .77, s.height * .74), Offset(s.width * .86, s.height * .88),
            Paint()..color = c.accentStrong..strokeWidth = 9..strokeCap = StrokeCap.round);
      });

  static Widget clock(BuildContext context) => _paint(context, (cv, s, c) {
        final ctr = Offset(s.width / 2, s.height * .48);
        final r = s.height * .4;
        cv.drawCircle(ctr, r, Paint()..color = c.surface3);
        cv.drawCircle(ctr, r * .8, Paint()..color = c.surface);
        cv.drawLine(ctr, ctr + Offset(0, -r * .55), Paint()..color = c.primary..strokeWidth = 7..strokeCap = StrokeCap.round);
        cv.drawLine(ctr, ctr + Offset(r * .4, r * .15), Paint()..color = c.accentStrong..strokeWidth = 6..strokeCap = StrokeCap.round);
        cv.drawCircle(ctr, 6, Paint()..color = c.primary);
        for (var i = 0; i < 12; i++) {
          final a = i * 3.14159 / 6;
          final o = Offset(r * .68 * math.sin(a), -r * .68 * math.cos(a));
          cv.drawCircle(ctr + o, i % 3 == 0 ? 3.5 : 2, Paint()..color = c.muted);
        }
      });

  static Widget offline(BuildContext context) => _paint(context, (cv, s, c) {
        final ctr = Offset(s.width / 2, s.height * .62);
        for (var i = 0; i < 3; i++) {
          final r = s.height * (.18 + i * .16);
          cv.drawArc(Rect.fromCircle(center: ctr, radius: r), 3.14159 * 1.2, 3.14159 * .6, false,
              Paint()..color = i == 0 ? c.primary : c.surface3..strokeWidth = 9..style = PaintingStyle.stroke..strokeCap = StrokeCap.round);
        }
        cv.drawCircle(ctr + const Offset(0, 6), 8, Paint()..color = c.primary);
        cv.drawLine(Offset(s.width * .25, s.height * .15), Offset(s.width * .75, s.height * .85),
            Paint()..color = c.accentStrong..strokeWidth = 8..strokeCap = StrokeCap.round);
      });
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.f);
  final void Function(Canvas, Size) f;
  @override
  void paint(Canvas canvas, Size size) => f(canvas, size);
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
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
      Icon(status == 'cancelled' ? LucideIcons.circleX : LucideIcons.circleCheck, size: 16, color: color),
      const SizedBox(width: 5),
      Flexible(child: Text(label, style: context.t.body(size: 13, weight: FontWeight.w700, color: color))),
    ]);
  }
}
