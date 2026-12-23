import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Light animations used across the app. Each one is a single short controller or tween, drawn only while it runs,
/// and none of them waits for data, so nothing loads slower. With "Remove animations" on in the phone's settings,
/// everything shows at once without motion.

bool _still(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

// ---------------------------------------------------------------- handwriting
/// Text that writes itself left to right, like a pen (one sweep with a soft edge). Plays once per [id] per app run.
class HandWrite extends StatefulWidget {
  const HandWrite(this.text, {super.key, required this.style, this.duration = const Duration(milliseconds: 1500), this.delay = Duration.zero, this.id, this.textAlign, this.maxLines = 2});
  final int maxLines;
  final String text;
  final TextStyle style;
  final Duration duration, delay;
  final TextAlign? textAlign;

  /// Plays only the first time a widget with this id is shown in this app run (then shows the text at once).
  final String? id;
  static final _played = <String>{};

  /// The handwriting font, with the app's own fonts for Hindi and Telugu letters.
  static TextStyle hand(TextStyle base) => base.copyWith(fontFamily: 'Hand', fontFamilyFallback: const ['Mukta', 'HindGuntur']);

  @override
  State<HandWrite> createState() => _HandWriteState();
}

class _HandWriteState extends State<HandWrite> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: widget.duration);
  bool started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started) return;
    started = true;
    final id = widget.id;
    if (_still(context) || (id != null && HandWrite._played.contains(id))) {
      a.value = 1;
      return;
    }
    if (id != null) HandWrite._played.add(id);
    Future.delayed(widget.delay, () {
      if (mounted) a.forward();
    });
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Text(widget.text, style: widget.style, textAlign: widget.textAlign, maxLines: widget.maxLines, overflow: TextOverflow.ellipsis);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: a,
        child: text,
        builder: (context, child) {
          if (a.value >= 1) return child!;
          final t = Curves.easeInOutSine.transform(a.value);
          final rtl = Directionality.of(context) == TextDirection.rtl;
          return ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => LinearGradient(
              begin: rtl ? Alignment.centerRight : Alignment.centerLeft,
              end: rtl ? Alignment.centerLeft : Alignment.centerRight,
              colors: const [Colors.white, Colors.white, Colors.transparent, Colors.transparent],
              stops: [0, (t * 1.08 - .06).clamp(0.0, 1.0), (t * 1.08).clamp(0.0, 1.0), 1],
            ).createShader(r),
            child: child,
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- confetti
/// Fixed in tests so screenshots repeat exactly.
@visibleForTesting
int? confettiSeed;

const _confettiColors = [Color(0xFFE8773F), Color(0xFFC2410C), Color(0xFFF5C542), Color(0xFF2F9E6B), Color(0xFF3B82F6), Color(0xFFE85D9E), Color(0xFFF5EEE1)];

/// Party poppers: two bursts from the bottom corners (and one from the top for [big]), about 2 seconds, then gone.
/// Drawn on top of everything and never blocks a tap.
void celebrate(BuildContext context, {bool big = true}) {
  if (_still(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => IgnorePointer(child: _Confetti(big: big, onDone: () => entry.remove())));
  overlay.insert(entry);
}

/// A small pop of confetti around one spot (an Add button, a bell): 26 pieces, under a second.
void popAt(BuildContext context, {Offset? at}) {
  if (_still(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  var origin = at;
  if (origin == null) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    origin = box.localToGlobal(box.size.center(Offset.zero));
  }
  late final OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => IgnorePointer(child: _Confetti(pop: origin, onDone: () => entry.remove())));
  overlay.insert(entry);
}

class _Piece {
  _Piece(this.x, this.y, this.vx, this.vy, this.spin, this.size, this.color, this.shape);
  double x, y, vx, vy, rot = 0;
  final double spin, size;
  final Color color;
  final int shape; // 0 strip, 1 dot, 2 square
}

class _Confetti extends StatefulWidget {
  const _Confetti({this.big = false, this.pop, required this.onDone});
  final bool big;
  final Offset? pop;
  final VoidCallback onDone;
  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController a;
  final pieces = <_Piece>[];
  Duration last = Duration.zero;
  final rnd = math.Random(confettiSeed);

  @override
  void initState() {
    super.initState();
    final pop = widget.pop != null;
    a = AnimationController(vsync: this, duration: Duration(milliseconds: pop ? 900 : 2400))
      ..addListener(_step)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) widget.onDone();
      })
      ..forward();
  }

  bool seeded = false;
  void _seed(Size size) {
    seeded = true;
    _Piece piece(double x, double y, double angle, double speed) => _Piece(
          x, y, math.cos(angle) * speed, math.sin(angle) * speed,
          (rnd.nextDouble() - .5) * 14, 5 + rnd.nextDouble() * 5,
          _confettiColors[rnd.nextInt(_confettiColors.length)], rnd.nextInt(3));
    final pop = widget.pop;
    if (pop != null) {
      for (var i = 0; i < 26; i++) {
        pieces.add(piece(pop.dx, pop.dy, rnd.nextDouble() * math.pi * 2, 140 + rnd.nextDouble() * 220));
      }
      return;
    }
    final n = widget.big ? 70 : 40;
    for (var i = 0; i < n; i++) {
      // left popper aims up-right, right popper up-left
      pieces.add(piece(0, size.height, -math.pi / 2 + .15 + rnd.nextDouble() * .75, 700 + rnd.nextDouble() * 650));
      pieces.add(piece(size.width, size.height, -math.pi / 2 - .15 - rnd.nextDouble() * .75, 700 + rnd.nextDouble() * 650));
    }
    if (widget.big) {
      for (var i = 0; i < 50; i++) {
        pieces.add(piece(rnd.nextDouble() * size.width, -20, math.pi / 2, 60 + rnd.nextDouble() * 160));
      }
    }
  }

  void _step() {
    final now = a.lastElapsedDuration ?? Duration.zero;
    final dt = ((now - last).inMicroseconds / 1e6).clamp(0.0, .05);
    last = now;
    for (final p in pieces) {
      p.vy += 900 * dt; // gravity
      p.vx *= 1 - 1.6 * dt; // air
      p.vy *= 1 - (p.vy > 0 ? 2.2 : 1.2) * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.rot += p.spin * dt;
    }
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: RepaintBoundary(
        child: LayoutBuilder(builder: (_, c) {
          if (!seeded) _seed(c.biggest);
          return CustomPaint(painter: _ConfettiPainter(pieces, a), size: c.biggest);
        }),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.a) : super(repaint: a);
  final List<_Piece> pieces;
  final AnimationController a;
  final paint_ = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final fade = a.value < .75 ? 1.0 : (1 - (a.value - .75) / .25);
    for (final p in pieces) {
      if (p.y > size.height + 30) continue;
      paint_.color = p.color.withValues(alpha: fade);
      canvas.save();
      canvas.translate(p.x, p.y);
      canvas.rotate(p.rot);
      switch (p.shape) {
        case 0:
          // a strip that turns over: its width follows the spin
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size * .5, height: p.size * 1.6 * math.cos(p.rot * 1.7).abs() + 1), paint_);
        case 1:
          canvas.drawCircle(Offset.zero, p.size * .38, paint_);
        default:
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size * .8, height: p.size * .8 * math.cos(p.rot).abs() + 1), paint_);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------------------------------------------------------------- entry and press
/// Rises and fades in when first built; items further down a list start a little later (only the first 8 wait).
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.index = 0, this.offset = 14});
  final Widget child;
  final int index;
  final double offset;
  @override
  Widget build(BuildContext context) {
    if (_still(context)) return child;
    final wait = math.min(index, 8) * 45;
    final total = 320 + wait;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(wait / total, 1, curve: Curves.easeOutCubic),
      child: child,
      builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, offset * (1 - v)), child: child)),
    );
  }
}

/// Shrinks a touch while pressed and springs back, so a tap feels physical.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.scale = .97});
  final Widget child;
  final double scale;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool down = false;
  Offset start = Offset.zero;
  void _set(bool v) {
    if (down != v) setState(() => down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (e) {
        start = e.position;
        _set(true);
      },
      // a finger that moves is scrolling, not pressing
      onPointerMove: (e) {
        if (down && (e.position - start).distance > 8) _set(false);
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: down ? widget.scale : 1,
        duration: Duration(milliseconds: down ? 90 : 260),
        curve: down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Plays a short bounce whenever [value] changes (cart count, unread count).
class Bump extends StatelessWidget {
  const Bump({super.key, required this.value, required this.child});
  final Object value;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (_still(context)) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey(value),
      tween: Tween(begin: 1.45, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Curves.elasticOut,
      child: child,
      builder: (_, s, child) => Transform.scale(scale: s, child: child),
    );
  }
}

// ---------------------------------------------------------------- fly to cart
final _cartTargets = <_CartTargetState>[];

/// Marks a cart icon as the place added products fly to; it gives a little jump when one lands.
class CartTarget extends StatefulWidget {
  const CartTarget({super.key, required this.child});
  final Widget child;
  @override
  State<CartTarget> createState() => _CartTargetState();
}

class _CartTargetState extends State<CartTarget> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final Animation<double> scale = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.35).chain(CurveTween(curve: Curves.easeOut)), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 1.35, end: 1.0).chain(CurveTween(curve: Curves.elasticOut)), weight: 65),
  ]).animate(a);

  @override
  void initState() {
    super.initState();
    _cartTargets.add(this);
  }

  @override
  void dispose() {
    _cartTargets.remove(this);
    a.dispose();
    super.dispose();
  }

  /// Where it is on screen, if it is showing now.
  Rect? get rect {
    if (!mounted || !TickerMode.valuesOf(context).enabled) return null;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    final o = box.localToGlobal(Offset.zero);
    return o & box.size;
  }

  void kick() {
    if (mounted) a.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(scale: scale, child: widget.child);
}

/// [child] (usually the product's picture) jumps from [context] (or [from]) in an arc into the cart icon on screen.
void flyToCart(BuildContext context, {required Widget child, Offset? from}) {
  if (_still(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  var start = from;
  if (start == null) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;
    start = box.localToGlobal(box.size.center(Offset.zero));
  }
  _CartTargetState? target;
  Rect? end;
  for (final t in _cartTargets.reversed) {
    final r = t.rect;
    if (r != null) {
      target = t;
      end = r;
      break;
    }
  }
  final mq = MediaQuery.of(context);
  final to = end?.center ?? Offset(mq.size.width - 36, mq.padding.top + 28);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: _Fly(
        from: start!,
        to: to,
        onDone: () {
          entry.remove();
          target?.kick();
        },
        child: child,
      ),
    ),
  );
  overlay.insert(entry);
}

class _Fly extends StatefulWidget {
  const _Fly({required this.from, required this.to, required this.onDone, required this.child});
  final Offset from, to;
  final VoidCallback onDone;
  final Widget child;
  @override
  State<_Fly> createState() => _FlyState();
}

class _FlyState extends State<_Fly> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))
    ..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const size = 64.0;
    final f = widget.from, t = widget.to;
    final ctrl = Offset((f.dx + t.dx) / 2, math.min(f.dy, t.dy) - 140);
    return SizedBox.expand(
      child: AnimatedBuilder(
        animation: a,
        builder: (_, child) {
          final v = Curves.easeInOutCubic.transform(a.value);
          final u = 1 - v;
          final p = f * (u * u) + ctrl * (2 * u * v) + t * (v * v); // along a curve over the top
          final grow = a.value < .15 ? Curves.easeOut.transform(a.value / .15) : 1.0;
          final s = (1.15 - .85 * v) * grow;
          final fade = a.value > .88 ? (1 - a.value) / .12 : 1.0;
          return Stack(children: [
            // a short trail of sparks behind it
            for (var i = 1; i <= 3; i++)
              Builder(builder: (_) {
                final w = (v - i * .06).clamp(0.0, 1.0);
                final q = f * ((1 - w) * (1 - w)) + ctrl * (2 * (1 - w) * w) + t * (w * w);
                return Positioned(
                  left: q.dx - 4,
                  top: q.dy - 4,
                  child: Opacity(
                    opacity: (fade * (1 - i / 4) * (v > .02 ? 1 : 0)).clamp(0.0, 1.0),
                    child: Container(width: 8, height: 8, decoration: BoxDecoration(color: _confettiColors[i], shape: BoxShape.circle)),
                  ),
                );
              }),
            Positioned(
              left: p.dx - size / 2,
              top: p.dy - size / 2,
              child: Opacity(
                opacity: fade.clamp(0.0, 1.0),
                child: Transform.rotate(angle: -.5 * v, child: Transform.scale(scale: s, child: child)),
              ),
            ),
          ]);
        },
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 12, offset: const Offset(0, 4))],
            border: Border.all(color: const Color(0xFFE8773F), width: 2.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: widget.child,
        ),
      ),
    );
  }
}
