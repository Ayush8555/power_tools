import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/tokens.dart';

/// Little moving pictures drawn on a canvas (no image files): a trolley that rolls with a box dropping in, a truck on
/// the road, a ringing bell, turning gears… Used on empty screens, order status and blockers.
///
/// Each is drawn in a 200 × 160 box scaled to fit, runs on one repeating controller inside its own layer, stops when
/// its screen is hidden (Flutter pauses tickers there) and stands still when the phone asks for less motion.

typedef SceneDraw = void Function(Canvas cv, double t, AppColors c);

class Scene extends StatefulWidget {
  const Scene._(this.draw, this.period, {this.colors, this.rest = .3});

  /// Colours to draw with; the screen's own when null (pass [AppColors.dark] on a dark band).
  final AppColors? colors;
  final SceneDraw draw;
  final Duration period;
  final double rest; // the frame shown when motion is off

  factory Scene.cart({AppColors? colors}) => Scene._(_cart, const Duration(milliseconds: 2600), colors: colors, rest: .5);
  factory Scene.search({AppColors? colors}) => Scene._(_search, const Duration(milliseconds: 3600), colors: colors);
  factory Scene.clock({AppColors? colors}) => Scene._(_clock, const Duration(seconds: 6), colors: colors);
  factory Scene.offline({AppColors? colors}) => Scene._(_offline, const Duration(milliseconds: 2400), colors: colors, rest: .45);
  factory Scene.bell({AppColors? colors}) => Scene._(_bell, const Duration(milliseconds: 2600), colors: colors, rest: .9);
  factory Scene.box({AppColors? colors}) => Scene._(_box, const Duration(milliseconds: 3200), colors: colors, rest: .4);
  factory Scene.truck({AppColors? colors}) => Scene._(_truck, const Duration(milliseconds: 1600), colors: colors);
  factory Scene.gears({AppColors? colors}) => Scene._(_gears, const Duration(seconds: 5), colors: colors);
  factory Scene.rocket({AppColors? colors}) => Scene._(_rocket, const Duration(milliseconds: 1400), colors: colors);
  factory Scene.trophy({AppColors? colors}) => Scene._(_trophy, const Duration(milliseconds: 3000), colors: colors, rest: .6);
  factory Scene.clipboard({AppColors? colors}) => Scene._(_clipboard, const Duration(milliseconds: 2800), colors: colors, rest: .6);
  factory Scene.packing({AppColors? colors}) => Scene._(_packing, const Duration(milliseconds: 2600), colors: colors, rest: .7);
  factory Scene.cancelled({AppColors? colors}) => Scene._(_cancelled, const Duration(milliseconds: 2400), colors: colors, rest: .6);

  /// The picture that fits an order's status.
  factory Scene.forStatus(String status, {AppColors? colors}) => switch (status) {
        'confirmed' => Scene.clipboard(colors: colors),
        'packed' => Scene.packing(colors: colors),
        'dispatched' => Scene.truck(colors: colors),
        'completed' => Scene.trophy(colors: colors),
        'cancelled' => Scene.cancelled(colors: colors),
        _ => Scene.clock(colors: colors),
      };

  @override
  State<Scene> createState() => _SceneState();
}

class _SceneState extends State<Scene> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: widget.period);
  bool? still;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (s == still) return;
    still = s;
    if (s) {
      a.value = widget.rest;
    } else {
      // a few rounds, then settle on the resting picture so the phone is not drawing all the time
      a.repeat(count: 3).whenCompleteOrCancel(() {
        if (mounted && !a.isAnimating) a.animateTo(widget.rest, duration: const Duration(milliseconds: 500));
      });
    }
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors ?? Theme.of(context).extension<AppColors>() ?? AppColors.light;
    return RepaintBoundary(child: CustomPaint(painter: _ScenePainter(a, widget.draw, c), size: Size.infinite));
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.a, this.draw, this.c) : super(repaint: a);
  final Animation<double> a;
  final SceneDraw draw;
  final AppColors c;
  @override
  void paint(Canvas canvas, Size size) {
    // fit the 200 × 160 drawing, centred
    final k = math.min(size.width / 200, size.height / 160);
    canvas.save();
    canvas.translate((size.width - 200 * k) / 2, (size.height - 160 * k) / 2);
    canvas.scale(k);
    draw(canvas, a.value, c);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ScenePainter old) => old.c != c || old.draw != draw;
}

// ---------------------------------------------------------------- helpers
const _gold = Color(0xFFF5C542);
const _orange = Color(0xFFE8773F);
const _card = Color(0xFFD9A066);
const _cardDark = Color(0xFFB57A3E);
const _tau = math.pi * 2;

Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => Paint()
  ..color = c
  ..strokeWidth = w
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

double _wave(double t, [double times = 1]) => math.sin(t * _tau * times);
double _ease(double x) => 1 - math.pow(1 - x.clamp(0.0, 1.0), 3).toDouble();
double _span(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);

/// The soft round backdrop and the floor shadow every scene stands on.
void _stage(Canvas cv, AppColors c, {double shadow = 1}) {
  cv.drawCircle(const Offset(100, 76), 68, _fill(c.surface2));
  cv.drawOval(Rect.fromCenter(center: const Offset(100, 146), width: 120 * shadow, height: 10), _fill(Colors.black.withValues(alpha: .09)));
}

void _star(Canvas cv, Offset o, double r, Color color) {
  if (r <= .2) return;
  final p = Path()
    ..moveTo(o.dx, o.dy - r)
    ..quadraticBezierTo(o.dx, o.dy, o.dx + r, o.dy)
    ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r)
    ..quadraticBezierTo(o.dx, o.dy, o.dx - r, o.dy)
    ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r);
  cv.drawPath(p, _fill(color));
}

/// Stars that grow and fade one after another.
void _twinkle(Canvas cv, double t, List<Offset> at, {Color color = _gold, double size = 7}) {
  for (var i = 0; i < at.length; i++) {
    final k = math.sin(((t * 2 + i / at.length) % 1) * math.pi);
    _star(cv, at[i], size * k * (i.isEven ? 1 : .7), color.withValues(alpha: k));
  }
}

final _glyphs = <(int, double, int), TextPainter>{};

/// A Lucide icon drawn on the canvas.
void _icon(Canvas cv, IconData icon, Offset centre, double size, Color color, {double angle = 0}) {
  final key = (icon.codePoint, size, color.toARGB32());
  final tp = _glyphs[key] ??= (TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: size, color: color, height: 1),
    ),
    textDirection: TextDirection.ltr,
  )..layout());
  if (_glyphs.length > 80) _glyphs.remove(_glyphs.keys.first);
  cv.save();
  cv.translate(centre.dx, centre.dy);
  if (angle != 0) cv.rotate(angle);
  tp.paint(cv, Offset(-tp.width / 2, -tp.height / 2));
  cv.restore();
}

void _wheel(Canvas cv, Offset o, double r, double turn, AppColors c) {
  cv.drawCircle(o, r, _fill(c.primary));
  cv.drawCircle(o, r * .45, _fill(c.surface3));
  for (var i = 0; i < 3; i++) {
    final a = turn + i * _tau / 3;
    cv.drawLine(o, o + Offset(math.cos(a), math.sin(a)) * r * .8, _line(c.surface3, 1.6));
  }
  cv.drawCircle(o, r * .18, _fill(c.primary));
}

Path _gear(Offset o, double r, int teeth, double turn) {
  final p = Path();
  final inner = r * .8;
  final n = teeth * 4;
  for (var i = 0; i <= n; i++) {
    final a = turn + i * _tau / n;
    final rr = (i % 4 == 1 || i % 4 == 2) ? r : inner;
    final pt = o + Offset(math.cos(a), math.sin(a)) * rr;
    if (i == 0) {
      p.moveTo(pt.dx, pt.dy);
    } else {
      p.lineTo(pt.dx, pt.dy);
    }
  }
  p.close();
  p.addOval(Rect.fromCircle(center: o, radius: r * .32));
  p.fillType = PathFillType.evenOdd;
  return p;
}

void _cardBox(Canvas cv, Rect r, {double flap = 0}) {
  // flaps behind (open by [flap] 0..1)
  final fl = Path()
    ..moveTo(r.left, r.top)
    ..lineTo(r.left - 14 * flap, r.top - 22 * flap)
    ..lineTo(r.left + r.width * .5 - 6 * flap, r.top - 10 * flap)
    ..lineTo(r.left + r.width * .5, r.top)
    ..close();
  final fr = Path()
    ..moveTo(r.right, r.top)
    ..lineTo(r.right + 14 * flap, r.top - 22 * flap)
    ..lineTo(r.right - r.width * .5 + 6 * flap, r.top - 10 * flap)
    ..lineTo(r.right - r.width * .5, r.top)
    ..close();
  if (flap > .02) {
    cv.drawPath(fl, _fill(_cardDark));
    cv.drawPath(fr, _fill(_cardDark));
  }
  cv.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), _fill(_card));
  cv.drawRect(Rect.fromLTWH(r.left, r.top, r.width, 6), _fill(_cardDark));
}

// ---------------------------------------------------------------- scenes
void _cart(Canvas cv, double t, AppColors c) {
  _stage(cv, c);
  final bob = _wave(t, 4) * 1.5;
  // speed lines
  for (var i = 0; i < 3; i++) {
    final x = 30 - ((t * 3 + i / 3) % 1) * 22;
    cv.drawLine(Offset(x, 70.0 + i * 14), Offset(x + 14, 70.0 + i * 14), _line(c.muted.withValues(alpha: .6), 3));
  }
  cv.save();
  cv.translate(0, bob);
  // a box drops in and bounces
  final p = t;
  if (p < .9) {
    final fall = _ease(_span(p, 0, .32));
    final squash = p > .32 && p < .45 ? math.sin(_span(p, .32, .45) * math.pi) * .18 : 0.0;
    final y = -20 + fall * 84;
    final w = 30 * (1 + squash), h = 24 * (1 - squash);
    final fade = 1 - _span(p, .78, .9);
    final box = Rect.fromLTWH(100 - w / 2, y + (24 - h), w, h);
    cv.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(3)), _fill(c.accentStrong.withValues(alpha: fade)));
    cv.drawRect(Rect.fromLTWH(box.center.dx - 3, box.top, 6, box.height), _fill(Colors.white.withValues(alpha: .55 * fade)));
  }
  // basket
  final basket = Path()
    ..moveTo(52, 62)
    ..lineTo(158, 62)
    ..lineTo(146, 106)
    ..lineTo(64, 106)
    ..close();
  cv.drawPath(basket, _fill(c.surface3.withValues(alpha: .92)));
  for (var i = 1; i < 4; i++) {
    final x = 52 + i * 106 / 4;
    cv.drawLine(Offset(x, 64), Offset(x - (x - 105) * .1, 104), _line(c.primary2.withValues(alpha: .35), 2));
  }
  cv.drawLine(const Offset(58, 84), const Offset(152, 84), _line(c.primary2.withValues(alpha: .35), 2));
  cv.drawPath(basket, _line(c.primary2, 3.5));
  // handle and frame
  cv.drawPath(
      Path()
        ..moveTo(26, 44)
        ..lineTo(44, 44)
        ..lineTo(64, 118)
        ..lineTo(148, 118),
      _line(c.primary2, 5));
  cv.restore();
  final turn = t * _tau * 4;
  _wheel(cv, Offset(74, 130 + bob * .3), 10, turn, c);
  _wheel(cv, Offset(138, 130 + bob * .3), 10, turn, c);
  _twinkle(cv, t, const [Offset(160, 36), Offset(40, 22), Offset(176, 92)]);
}

void _search(Canvas cv, double t, AppColors c) {
  _stage(cv, c);
  // a page of lines
  final page = RRect.fromLTRBR(56, 24, 134, 134, const Radius.circular(8));
  cv.drawRRect(page.shift(const Offset(5, 5)), _fill(c.surface3.withValues(alpha: .6)));
  cv.drawRRect(page, _fill(c.surface));
  cv.drawRRect(page, _line(c.line, 2));
  for (var i = 0; i < 6; i++) {
    cv.drawRRect(RRect.fromLTRBR(68, 40.0 + i * 14, i.isEven ? 122 : 108, 46.0 + i * 14, const Radius.circular(3)), _fill(c.surface3));
  }
  // the lens wanders over it
  final o = Offset(108 + 26 * _wave(t), 80 + 16 * _wave(t, 2));
  cv.drawLine(o + const Offset(18, 18), o + const Offset(40, 40), _line(c.accentStrong, 11));
  cv.drawCircle(o, 25, _fill(c.bg.withValues(alpha: .55)));
  cv.drawCircle(o, 25, _line(c.primary, 7));
  cv.drawArc(Rect.fromCircle(center: o, radius: 16), math.pi * 1.1, math.pi * .45, false, _line(Colors.white.withValues(alpha: .8), 3.5));
  _twinkle(cv, t, const [Offset(42, 40), Offset(160, 30), Offset(168, 112)]);
}

void _clock(Canvas cv, double t, AppColors c) {
  _stage(cv, c);
  const ctr = Offset(100, 78);
  // little bells on top shake
  final shake = _wave(t, 12) * .12 * (t < .25 ? 1 : 0);
  for (final side in [-1.0, 1.0]) {
    cv.save();
    cv.translate(100 + side * 34, 34);
    cv.rotate(side * .5 + shake);
    cv.drawArc(Rect.fromCircle(center: Offset.zero, radius: 13), math.pi, math.pi, true, _fill(c.accentStrong));
    cv.restore();
  }
  cv.drawCircle(ctr, 50, _fill(c.primary));
  cv.drawCircle(ctr, 43, _fill(c.surface));
  for (var i = 0; i < 12; i++) {
    final a = i * _tau / 12;
    cv.drawCircle(ctr + Offset(math.sin(a), -math.cos(a)) * 34, i % 3 == 0 ? 3.2 : 1.8, _fill(c.muted));
  }
  final m = t * _tau;
  final h = t * _tau / 12 + 1.9;
  cv.drawLine(ctr, ctr + Offset(math.sin(h), -math.cos(h)) * 20, _line(c.primary, 6));
  cv.drawLine(ctr, ctr + Offset(math.sin(m), -math.cos(m)) * 30, _line(c.accentStrong, 4));
  final sec = (t * 60).floorToDouble() / 60 * _tau * 6;
  cv.drawLine(ctr, ctr + Offset(math.sin(sec), -math.cos(sec)) * 34, _line(_orange, 1.6));
  cv.drawCircle(ctr, 5, _fill(c.primary));
  // legs
  cv.drawLine(const Offset(72, 120), const Offset(64, 134), _line(c.primary, 6));
  cv.drawLine(const Offset(128, 120), const Offset(136, 134), _line(c.primary, 6));
  _twinkle(cv, t * 2, const [Offset(36, 50), Offset(166, 60), Offset(158, 128)]);
}

void _offline(Canvas cv, double t, AppColors c) {
  _stage(cv, c);
  const ctr = Offset(100, 112);
  for (var i = 0; i < 3; i++) {
    final on = _span(t, i * .14, i * .14 + .12) * (1 - _span(t, .62, .75));
    final r = 24.0 + i * 24;
    cv.drawArc(Rect.fromCircle(center: ctr, radius: r), math.pi * 1.22, math.pi * .56, false,
        _line(Color.lerp(c.surface3, c.primary, on)!, 10));
  }
  cv.drawCircle(ctr, 8, _fill(c.primary));
  // the cross pulses when the signal drops
  final x = _span(t, .66, .8);
  final pulse = 1 + .08 * _wave(t, 3) * x;
  cv.save();
  cv.translate(100, 76);
  cv.scale(pulse);
  cv.drawLine(const Offset(-46, -46), const Offset(46, 46), _line(c.accentStrong.withValues(alpha: .25 + .75 * x), 9));
  cv.restore();
  // a plug swinging at the side
  cv.save();
  cv.translate(160, 20);
  cv.rotate(_wave(t) * .18);
  cv.drawLine(Offset.zero, const Offset(0, 54), _line(c.muted, 3));
  cv.drawRRect(RRect.fromLTRBR(-9, 54, 9, 72, const Radius.circular(3)), _fill(c.primary2));
  cv.drawLine(const Offset(-4, 72), const Offset(-4, 80), _line(c.primary2, 3));
  cv.drawLine(const Offset(4, 72), const Offset(4, 80), _line(c.primary2, 3));
  cv.restore();
}

void _bell(Canvas cv, double t, AppColors c) {
  _stage(cv, c);
  final ring = t < .55 ? (1 - t / .55) : 0.0; // rings, then rests
  final swing = _wave(t, 5) * .38 * ring;
  // ring waves
  for (final side in [-1.0, 1.0]) {
    for (var i = 0; i < 2; i++) {
      final k = ((t * 5 + i * .5) % 1);
      final alpha = (1 - k) * ring;
      if (alpha < .05) continue;
      cv.drawArc(Rect.fromCircle(center: const Offset(100, 72), radius: 56 + k * 16), side < 0 ? math.pi * .85 : -math.pi * .15, math.pi * .3, false,
          _line(c.accentStrong.withValues(alpha: alpha), 4));
    }
  }
  cv.save();
  cv.translate(100, 26);
  cv.rotate(swing);
  // clapper swings the other way
  cv.save();
  cv.rotate(-swing * 1.4);
  cv.drawCircle(const Offset(0, 98), 9, _fill(c.primary2));
  cv.restore();
  final bell = Path()
    ..moveTo(-8, 8)
    ..quadraticBezierTo(-38, 14, -40, 60)
    ..quadraticBezierTo(-42, 78, -54, 90)
    ..lineTo(54, 90)
    ..quadraticBezierTo(42, 78, 40, 60)
    ..quadraticBezierTo(38, 14, 8, 8)
    ..close();
  cv.drawPath(bell, _fill(_gold));
  cv.drawPath(bell, _line(const Color(0xFFC99A1E), 3));
  cv.drawLine(const Offset(-24, 30), const Offset(-30, 66), _line(Colors.white.withValues(alpha: .6), 5));
  cv.drawCircle(Offset.zero, 8, _fill(const Color(0xFFC99A1E)));
  cv.restore();
  // a red dot pops on
  final pop = _ease(_span(t, .05, .2));
  cv.drawCircle(const Offset(136, 34), 11 * pop, _fill(c.accentStrong));
  _twinkle(cv, t, const [Offset(34, 40), Offset(170, 104)]);
}

void _box(Canvas cv, double t, AppColors c) {
  _stage(cv, c);
  final open = (math.sin(t * _tau - math.pi / 2) + 1) / 2; // 0 → 1 → 0
  // tools peek out as the flaps open
  final rise = _ease(open) * 30;
  cv.save();
  cv.clipRect(const Rect.fromLTRB(0, 0, 200, 86));
  _icon(cv, LucideIcons.wrench, Offset(84, 92 - rise), 42, c.primary2, angle: -.4);
  _icon(cv, LucideIcons.hammer, Offset(118, 96 - rise * .9), 40, _orange, angle: .35);
  cv.restore();
  _cardBox(cv, const Rect.fromLTRB(54, 84, 146, 140), flap: open);
  cv.drawRect(const Rect.fromLTRB(92, 84, 108, 140), _fill(Colors.white.withValues(alpha: .25)));
  if (open > .7) _twinkle(cv, t, const [Offset(64, 40), Offset(140, 34), Offset(100, 22)], size: 8);
}

void _truck(Canvas cv, double t, AppColors c) {
  // road
  cv.drawCircle(const Offset(100, 76), 68, _fill(c.surface2));
  final road = RRect.fromLTRBR(8, 136, 192, 152, const Radius.circular(8));
  cv.drawRRect(road, _fill(c.primary.withValues(alpha: .85)));
  cv.save();
  cv.clipRRect(road);
  for (var i = 0; i < 6; i++) {
    final x = ((i * 44 - t * 88) % 264) - 32;
    cv.drawLine(Offset(x, 144), Offset(x + 20, 144), _line(_gold, 3));
  }
  cv.restore();
  // smoke puffs
  for (var i = 0; i < 3; i++) {
    final k = (t + i / 3) % 1;
    cv.drawCircle(Offset(30 - k * 26, 118 - k * 16), 4 + k * 9, _fill(c.muted.withValues(alpha: .35 * (1 - k))));
  }
  // speed lines
  for (var i = 0; i < 3; i++) {
    final x = 24 - ((t * 2 + i / 3) % 1) * 20;
    cv.drawLine(Offset(x, 66.0 + i * 16), Offset(x + 16, 66.0 + i * 16), _line(c.muted.withValues(alpha: .55), 3));
  }
  final bob = _wave(t, 4) * 1.4;
  cv.save();
  cv.translate(0, bob);
  // cargo with a parcel mark
  cv.drawRRect(RRect.fromLTRBR(38, 62, 124, 122, const Radius.circular(6)), _fill(c.accentStrong));
  cv.drawRRect(RRect.fromLTRBR(38, 62, 124, 70, const Radius.circular(6)), _fill(Colors.white.withValues(alpha: .18)));
  _icon(cv, LucideIcons.packageCheck, const Offset(81, 94), 30, AppColors.splashCream);
  // cab
  final cab = Path()
    ..moveTo(126, 122)
    ..lineTo(126, 78)
    ..lineTo(150, 78)
    ..quadraticBezierTo(158, 78, 162, 90)
    ..lineTo(168, 104)
    ..lineTo(168, 122)
    ..close();
  cv.drawPath(cab, _fill(c.primary));
  cv.drawPath(
      Path()
        ..moveTo(132, 84)
        ..lineTo(150, 84)
        ..lineTo(158, 100)
        ..lineTo(132, 100)
        ..close(),
      _fill(const Color(0xFF9CC7E8)));
  cv.drawCircle(const Offset(166, 112), 3, _fill(_gold));
  // exhaust pipe
  cv.drawRect(const Rect.fromLTRB(30, 114, 40, 118), _fill(c.primary2));
  cv.restore();
  final turn = t * _tau * 3;
  _wheel(cv, const Offset(64, 126), 12, turn, c);
  _wheel(cv, const Offset(146, 126), 12, turn, c);
}

void _gears(Canvas cv, double t, AppColors c) {
  _stage(cv, c);
  final a = t * _tau;
  cv.drawPath(_gear(const Offset(80, 86), 44, 10, a), _fill(c.primary2));
  cv.drawPath(_gear(const Offset(141, 56), 27, 6, -a * 10 / 6 + .26), _fill(c.accentStrong));
  cv.drawPath(_gear(const Offset(150, 118), 20, 5, -a * 2 + .4), _fill(_orange.withValues(alpha: .85)));
  // sparks where they meet
  final k = (t * 6) % 1;
  for (var i = 0; i < 3; i++) {
    final ang = -1.1 + i * .5;
    final p = const Offset(116, 70) + Offset(math.cos(ang), math.sin(ang)) * (6 + k * 18);
    cv.drawCircle(p, 2.4 * (1 - k), _fill(_gold.withValues(alpha: 1 - k)));
  }
  _twinkle(cv, t * 2, const [Offset(36, 36), Offset(176, 92)]);
}

void _rocket(Canvas cv, double t, AppColors c) {
  _stage(cv, c, shadow: .7);
  // stars streaming past
  for (var i = 0; i < 7; i++) {
    final x = 30.0 + (i * 23) % 140;
    final y = ((i * 37 + t * 220) % 170) - 10;
    cv.drawLine(Offset(x, y), Offset(x, y + 12), _line(c.muted.withValues(alpha: .5), 2.5));
  }
  final bob = _wave(t, 2) * 3;
  cv.save();
  cv.translate(100, 76 + bob);
  // flame
  final f = 1 + .25 * _wave(t, 7);
  final flame = Path()
    ..moveTo(-12, 34)
    ..quadraticBezierTo(0, 34 + 40 * f, 12, 34)
    ..close();
  cv.drawPath(flame, _fill(_orange));
  cv.drawPath(
      Path()
        ..moveTo(-6, 34)
        ..quadraticBezierTo(0, 34 + 22 * f, 6, 34)
        ..close(),
      _fill(_gold));
  // fins
  cv.drawPath(
      Path()
        ..moveTo(-16, 10)
        ..lineTo(-30, 36)
        ..lineTo(-14, 32)
        ..close(),
      _fill(c.accentStrong));
  cv.drawPath(
      Path()
        ..moveTo(16, 10)
        ..lineTo(30, 36)
        ..lineTo(14, 32)
        ..close(),
      _fill(c.accentStrong));
  // body
  final body = Path()
    ..moveTo(0, -54)
    ..quadraticBezierTo(24, -30, 18, 34)
    ..lineTo(-18, 34)
    ..quadraticBezierTo(-24, -30, 0, -54)
    ..close();
  cv.drawPath(body, _fill(c.surface));
  cv.drawPath(body, _line(c.primary, 3.5));
  cv.drawCircle(const Offset(0, -12), 9, _fill(const Color(0xFF9CC7E8)));
  cv.drawCircle(const Offset(0, -12), 9, _line(c.primary, 3));
  cv.restore();
  _twinkle(cv, t, const [Offset(40, 30), Offset(162, 44), Offset(150, 120)]);
}

void _trophy(Canvas cv, double t, AppColors c) {
  // turning rays behind
  cv.drawCircle(const Offset(100, 76), 68, _fill(c.surface2));
  cv.save();
  cv.translate(100, 70);
  cv.rotate(t * _tau / 4);
  for (var i = 0; i < 12; i++) {
    cv.rotate(_tau / 12);
    cv.drawPath(
        Path()
          ..moveTo(-5, -30)
          ..lineTo(0, -66)
          ..lineTo(5, -30)
          ..close(),
        _fill(_gold.withValues(alpha: .22)));
  }
  cv.restore();
  cv.drawOval(Rect.fromCenter(center: const Offset(100, 146), width: 100, height: 10), _fill(Colors.black.withValues(alpha: .09)));
  final up = _ease(_span(t, 0, .2));
  final y = 8 * (1 - up);
  // cup
  final cup = Path()
    ..moveTo(70, 34 + y)
    ..lineTo(130, 34 + y)
    ..quadraticBezierTo(130, 92 + y, 100, 96 + y)
    ..quadraticBezierTo(70, 92 + y, 70, 34 + y)
    ..close();
  cv.drawPath(
      Path()..addArc(Rect.fromCircle(center: Offset(70, 52 + y), radius: 14), math.pi * .5, math.pi), _line(const Color(0xFFC99A1E), 6));
  cv.drawPath(
      Path()..addArc(Rect.fromCircle(center: Offset(130, 52 + y), radius: 14), -math.pi * .5, math.pi), _line(const Color(0xFFC99A1E), 6));
  cv.drawPath(cup, _fill(_gold));
  cv.drawRect(Rect.fromLTRB(94, 94 + y, 106, 116 + y), _fill(const Color(0xFFC99A1E)));
  cv.drawRRect(RRect.fromLTRBR(76, 116 + y, 124, 132 + y, const Radius.circular(4)), _fill(c.primary));
  // shine sweeps across
  final sx = 60 + _span(t, .25, .55) * 90;
  cv.save();
  cv.clipPath(cup);
  cv.drawLine(Offset(sx, 30 + y), Offset(sx - 26, 100 + y), _line(Colors.white.withValues(alpha: .7), 8));
  cv.restore();
  _star(cv, Offset(100, 60 + y), 10, Colors.white.withValues(alpha: .85));
  // confetti falling
  const colors = [Color(0xFFE8773F), Color(0xFF2F9E6B), Color(0xFF3B82F6), Color(0xFFE85D9E), _gold];
  for (var i = 0; i < 14; i++) {
    final x = 22.0 + (i * 47) % 160 + 6 * _wave(t + i * .1, 2);
    final yy = ((i * 29 + t * 170) % 180) - 14;
    cv.save();
    cv.translate(x, yy);
    cv.rotate(t * _tau * 2 + i);
    cv.drawRect(const Rect.fromLTWH(-3, -1.5, 6, 3), _fill(colors[i % colors.length]));
    cv.restore();
  }
}

void _clipboard(Canvas cv, double t, AppColors c) {
  _stage(cv, c);
  cv.drawRRect(RRect.fromLTRBR(58, 26, 142, 138, const Radius.circular(10)), _fill(c.primary2));
  cv.drawRRect(RRect.fromLTRBR(64, 36, 136, 132, const Radius.circular(6)), _fill(c.surface));
  cv.drawRRect(RRect.fromLTRBR(82, 18, 118, 36, const Radius.circular(6)), _fill(c.muted));
  for (var i = 0; i < 3; i++) {
    cv.drawRRect(RRect.fromLTRBR(74, 50.0 + i * 13, i == 1 ? 110 : 126, 55.0 + i * 13, const Radius.circular(3)), _fill(c.surface3));
  }
  // a green tick draws itself, holds, fades
  final draw = _ease(_span(t, .05, .4));
  final fade = 1 - _span(t, .85, 1);
  final tick = Path()
    ..moveTo(82, 104)
    ..lineTo(96, 118)
    ..lineTo(122, 88);
  final m = tick.computeMetrics().first;
  cv.drawCircle(const Offset(102, 104), 24 * _ease(_span(t, 0, .2)), _fill(c.success.withValues(alpha: .16 * fade)));
  cv.drawPath(m.extractPath(0, m.length * draw), _line(c.success.withValues(alpha: fade), 8));
  if (draw > .98) _twinkle(cv, t, const [Offset(150, 40), Offset(46, 60), Offset(154, 112)], size: 9);
}

void _packing(Canvas cv, double t, AppColors c) {
  _stage(cv, c);
  final drop = _ease(_span(t, 0, .25));
  final y = -24 * (1 - drop);
  final box = Rect.fromLTRB(48, 70 + y, 152, 136 + y);
  _cardBox(cv, box);
  // lid line and label
  cv.drawLine(Offset(48, 82 + y), Offset(152, 82 + y), _line(_cardDark, 2));
  cv.drawRRect(RRect.fromLTRBR(116, 104 + y, 144, 126 + y, const Radius.circular(3)), _fill(Colors.white.withValues(alpha: .8)));
  for (var i = 0; i < 3; i++) {
    cv.drawLine(Offset(120, 110 + y + i * 5), Offset(140 - i * 4, 110 + y + i * 5), _line(c.muted, 1.6));
  }
  // tape pulled across
  final tape = _ease(_span(t, .3, .7));
  cv.drawRect(Rect.fromLTRB(46, 76 + y, 46 + 108 * tape, 88 + y), _fill(c.accentStrong.withValues(alpha: .85)));
  if (tape > 0 && tape < 1) {
    // the dispenser riding along
    cv.drawCircle(Offset(46 + 108 * tape, 82 + y), 10, _fill(c.primary));
    cv.drawCircle(Offset(46 + 108 * tape, 82 + y), 4, _fill(c.surface3));
  }
  if (tape >= 1) _twinkle(cv, t, const [Offset(40, 50), Offset(160, 48), Offset(100, 36)], size: 9);
}

void _cancelled(Canvas cv, double t, AppColors c) {
  _stage(cv, c);
  final wob = _wave(t, 2) * .06;
  cv.save();
  cv.translate(100, 82);
  cv.rotate(wob);
  cv.drawRRect(RRect.fromLTRBR(-44, -46, 44, 50, const Radius.circular(8)), _fill(c.surface));
  cv.drawRRect(RRect.fromLTRBR(-44, -46, 44, 50, const Radius.circular(8)), _line(c.line, 2));
  for (var i = 0; i < 4; i++) {
    cv.drawRRect(RRect.fromLTRBR(-32, -32.0 + i * 14, i.isOdd ? 16 : 32, -27.0 + i * 14, const Radius.circular(3)), _fill(c.surface3));
  }
  cv.restore();
  final k = 1 + .06 * _wave(t, 2);
  cv.save();
  cv.translate(132, 112);
  cv.scale(k);
  cv.drawCircle(Offset.zero, 22, _fill(c.danger));
  cv.drawLine(const Offset(-9, -9), const Offset(9, 9), _line(Colors.white, 5));
  cv.drawLine(const Offset(9, -9), const Offset(-9, 9), _line(Colors.white, 5));
  cv.restore();
}
