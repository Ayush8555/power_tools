import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';

/// Drawn graphics (no photos to download): the workshop tool pattern, the hero band with a turning gear and
/// sparks, and small decorations. Each is painted once into its own layer; the few that move use one controller.

bool _still(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

// ---------------------------------------------------------------- tool pattern
/// Faint line drawings of tools (drill, wrench, gear, hammer…) tiled behind a dark band. Fills its parent.
class ToolPattern extends StatelessWidget {
  const ToolPattern({super.key, this.color = Colors.white, this.opacity = .07});
  final Color color;
  final double opacity;
  static const _tile = 720.0;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: ClipRect(
            child: LayoutBuilder(builder: (_, box) {
              final cols = (box.maxWidth / _tile).ceil().clamp(1, 4);
              final rows = (box.maxHeight / _tile).ceil().clamp(1, 4);
              final tile = SvgPicture.asset(
                'assets/graphics/tools_pattern.svg',
                width: _tile,
                height: _tile,
                colorFilter: ColorFilter.mode(color.withValues(alpha: opacity), BlendMode.srcIn),
              );
              return OverflowBox(
                alignment: Alignment.topLeft,
                maxWidth: cols * _tile,
                maxHeight: rows * _tile,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (var r = 0; r < rows; r++) Row(mainAxisSize: MainAxisSize.min, children: [for (var c = 0; c < cols; c++) tile]),
                ]),
              );
            }),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- sparks
/// Little four-point stars that twinkle in turn. [t] goes 0 → 1 and repeats.
class _SparkPainter extends CustomPainter {
  _SparkPainter(this.t, this.color, this.spots) : super(repaint: t);
  final Animation<double> t;
  final Color color;
  final List<Offset> spots; // 0..1 positions
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (var i = 0; i < spots.length; i++) {
      final phase = (t.value + i / spots.length) % 1;
      final k = math.sin(phase * math.pi); // 0 → 1 → 0
      if (k < .05) continue;
      final r = (3 + (i % 3) * 2.2) * k;
      final c = Offset(spots[i].dx * size.width, spots[i].dy * size.height);
      final path = Path()
        ..moveTo(c.dx, c.dy - r * 2)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + r * 2, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r * 2)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - r * 2, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r * 2);
      canvas.drawPath(path, p..color = color.withValues(alpha: .35 + .65 * k));
    }
  }

  @override
  bool shouldRepaint(covariant _SparkPainter old) => false;
}

// ---------------------------------------------------------------- hero band
/// The dark workshop band at the top of sign-in and sign-up: tool pattern, a warm glow, a slowly turning gear,
/// a drill and twinkling sparks on the right, [child] on the left.
class WorkshopHero extends StatefulWidget {
  const WorkshopHero({super.key, required this.child, this.height = 230, this.art = true});
  final Widget child;
  final double height;
  final bool art;
  @override
  State<WorkshopHero> createState() => _WorkshopHeroState();
}

class _WorkshopHeroState extends State<WorkshopHero> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(seconds: 16));
  bool started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!started) {
      started = true;
      if (!_still(context)) a.repeat();
    }
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const cream = AppColors.splashCream;
    const orange = Color(0xFFE8773F);
    final h = widget.height;
    return Container(
      height: h + MediaQuery.paddingOf(context).top,
      decoration: const BoxDecoration(
        color: AppColors.splashBg,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        const ToolPattern(color: cream, opacity: .06),
        // warm glow behind the art
        Positioned(
          right: -h * .35,
          top: -h * .1,
          child: Container(
            width: h * 1.3,
            height: h * 1.3,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [Color(0x55C2410C), Color(0x00C2410C)]),
            ),
          ),
        ),
        if (widget.art) ...[
          Positioned(
            right: -h * .16,
            top: MediaQuery.paddingOf(context).top + h * .2,
            child: RotationTransition(
              turns: a,
              child: Icon(LucideIcons.cog, size: h * .78, color: orange.withValues(alpha: .28)),
            ),
          ),
          Positioned(
            right: h * .14,
            bottom: h * .12,
            child: AnimatedBuilder(
              animation: a,
              builder: (_, child) => Transform.translate(offset: Offset(0, 5 * math.sin(a.value * math.pi * 8)), child: child),
              child: Transform.rotate(angle: -.18, child: Icon(LucideIcons.drill, size: h * .42, color: cream)),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _SparkPainter(
                  _Fast(a, 4), const Color(0xFFF5C542),
                  const [Offset(.62, .30), Offset(.92, .22), Offset(.70, .78), Offset(.95, .62), Offset(.55, .58), Offset(.83, .45)]),
              ),
            ),
          ),
        ],
        Positioned.fill(
          child: SafeArea(bottom: false, child: widget.child),
        ),
      ]),
    );
  }
}

/// [parent] running [times] as fast (so one controller can drive a slow gear and quick sparks).
class _Fast extends Animation<double> with AnimationWithParentMixin<double> {
  _Fast(this.parent, this.times);
  @override
  final Animation<double> parent;
  final int times;
  @override
  double get value => (parent.value * times) % 1;
}

// ---------------------------------------------------------------- success rings
/// Two rings that spread out from behind a success mark, once.
class RingBurst extends StatelessWidget {
  const RingBurst({super.key, required this.child, required this.color, this.size = 76});
  final Widget child;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) {
    if (_still(context)) return child;
    return SizedBox(
      width: size * 2,
      height: size * 1.6,
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        for (final d in const [0, 260])
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 1100 + d),
            curve: Interval(d / (1100 + d), 1, curve: Curves.easeOutCubic),
            builder: (_, v, _) => Opacity(
              opacity: (1 - v) * (v > 0 ? 1 : 0),
              child: Container(
                width: size * (1 + v * .9),
                height: size * (1 + v * .9),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color, width: 3 * (1 - v) + .5)),
              ),
            ),
          ),
        child,
      ]),
    );
  }
}

// ---------------------------------------------------------------- photo backdrop
/// A soft studio light behind a product photo: lighter in the middle, a floor shadow under it.
class StudioBackdrop extends StatelessWidget {
  const StudioBackdrop({super.key, required this.base});
  final Color base;
  @override
  Widget build(BuildContext context) {
    final light = Color.lerp(base, Colors.white, .45)!;
    return IgnorePointer(
      child: Stack(fit: StackFit.expand, children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(center: const Alignment(0, -.15), radius: .85, colors: [light, base]),
          ),
        ),
        Align(
          alignment: const Alignment(0, .78),
          child: FractionallySizedBox(
            widthFactor: .55,
            heightFactor: .07,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(200),
                gradient: RadialGradient(colors: [Colors.black.withValues(alpha: .16), Colors.black.withValues(alpha: 0)]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Sun, sunset or moon by the hour, for a greeting.
IconData dayIcon([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h >= 5 && h < 12) return LucideIcons.sunrise;
  if (h >= 12 && h < 17) return LucideIcons.sun;
  if (h >= 17 && h < 20) return LucideIcons.sunset;
  return LucideIcons.moon;
}
