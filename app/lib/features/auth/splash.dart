import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/env.dart';
import '../../core/router.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/graphics.dart';
import '../../core/widgets/motion.dart';
import '../../l10n/app_localizations.dart';

/// Dark splash (PRD 6.1): the shop name slides in word by word, then the router takes over.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});
  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..forward();

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) ref.read(splashDoneProvider.notifier).done();
    });
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = Env.brand.toUpperCase().split(' ');
    final first = words.first;
    final rest = words.skip(1).join(' ');
    Widget line(String t, double from, double size, Color color) {
      final anim = CurvedAnimation(parent: a, curve: Interval(from, (from + .45).clamp(0, 1), curve: Curves.easeOutCubic));
      return AnimatedBuilder(
        animation: anim,
        builder: (_, child) => Opacity(
          opacity: anim.value,
          child: Transform.translate(offset: Offset(0, 18 * (1 - anim.value)), child: child),
        ),
        child: Text(t,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'BigShoulders', fontWeight: FontWeight.w800, fontSize: size, height: .95, color: color, letterSpacing: 1)),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: AppColors.splashBg),
      child: Scaffold(
        backgroundColor: AppColors.splashBg,
        body: Stack(children: [
          const ToolPattern(color: AppColors.splashCream, opacity: .05),
          // a warm glow and a big gear turning in behind the name
          Center(
            child: AnimatedBuilder(
              animation: a,
              builder: (_, _) {
                final v = Curves.easeOutCubic.transform(a.value);
                return Opacity(
                  opacity: v,
                  child: Transform.rotate(
                    angle: -.6 + v * .6,
                    child: Transform.scale(
                      scale: .7 + .3 * v,
                      child: Container(
                        width: 380,
                        height: 380,
                        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x40C2410C), Color(0x00C2410C)])),
                        child: Icon(LucideIcons.cog, size: 330, color: const Color(0xFFE8773F).withValues(alpha: .10)),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            line(first, 0, 64, AppColors.splashCream),
            const SizedBox(height: 4),
            line(rest, .25, 40, const Color(0xFFE8773F)),
            const SizedBox(height: 22),
            AnimatedBuilder(
              animation: a,
              builder: (_, _) => Container(
                width: 120 * Curves.easeOut.transform(((a.value - .4) / .6).clamp(0, 1)),
                height: 3,
                color: const Color(0xFFC2410C),
              ),
            ),
            const SizedBox(height: 26),
            // the welcome writes itself, like a pen, while the app gets ready (no extra wait)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: HandWrite(
                S.of(context).welcome_line,
                textAlign: TextAlign.center,
                delay: const Duration(milliseconds: 380),
                duration: const Duration(milliseconds: 1050),
                style: HandWrite.hand(const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: AppColors.splashCream, height: 1.15)),
              ),
            ),
          ]),
        ),
        ]),
      ),
    );
  }
}
