import 'package:flutter/material.dart';

/// Workshop Kraft colour tokens (PRD 2.1). The only place in the app where hex values live.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.line,
    required this.text,
    required this.text2,
    required this.muted,
    required this.primary,
    required this.primary2,
    required this.onPrimary,
    required this.accent,
    required this.accentStrong,
    required this.tile,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
  });

  final Color bg, surface, surface2, surface3, line, text, text2, muted;
  final Color primary, primary2, onPrimary, accent, accentStrong, tile;
  final Color success, warning, danger, info;

  static const light = AppColors(
    bg: Color(0xFFE9DFCC),
    surface: Color(0xFFF6EFE2),
    surface2: Color(0xFFDFD2BA),
    surface3: Color(0xFFD4C5A9),
    line: Color(0xFFD2C3A6),
    text: Color(0xFF1B1712),
    text2: Color(0xFF3D352A),
    muted: Color(0xFF746A5A),
    primary: Color(0xFF1B1712),
    primary2: Color(0xFF3A3127),
    onPrimary: Color(0xFFF5EEE1),
    accent: Color(0xFFB43C0A),
    accentStrong: Color(0xFFC2410C),
    tile: Color(0xFFE1D4BC),
    success: Color(0xFF2F7D4F),
    warning: Color(0xFFB7791F),
    danger: Color(0xFFB42318),
    info: Color(0xFF2B5C8A),
  );

  static const dark = AppColors(
    bg: Color(0xFF16130E),
    surface: Color(0xFF201B15),
    surface2: Color(0xFF29231B),
    surface3: Color(0xFF332C22),
    line: Color(0xFF3A3226),
    text: Color(0xFFEDE3D0),
    text2: Color(0xFFCFC2AA),
    muted: Color(0xFF9A8E7A),
    primary: Color(0xFFD8C39A),
    primary2: Color(0xFFC7AF82),
    onPrimary: Color(0xFF16130E),
    accent: Color(0xFFE8773F),
    accentStrong: Color(0xFFC2410C),
    tile: Color(0xFF231E17),
    success: Color(0xFF6FCF97),
    warning: Color(0xFFE8B04A),
    danger: Color(0xFFF0705F),
    info: Color(0xFF8DB4E2),
  );

  /// Banner slides (PRD 2.2) — same in light and dark.
  static const banners = [
    BannerColors(Color(0xFFC2410C), Color(0xFFFBF2E4), Color(0xFF1B1712), Color(0xFFF5EEE1), Color(0xFFFFD9B8)),
    BannerColors(Color(0xFF1B1712), Color(0xFFF5EEE1), Color(0xFFC2410C), Color(0xFFFFFFFF), Color(0xFFE0A46E)),
    BannerColors(Color(0xFF6B5B3E), Color(0xFFF5EEE1), Color(0xFFF5EEE1), Color(0xFF1B1712), Color(0xFFF2D6A2)),
  ];

  /// Splash screen (PRD 6.1).
  static const splashBg = Color(0xFF16130E);
  static const splashCream = Color(0xFFF2E2C8);
  static const scrim = Color(0x80000000);

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      bg: l(bg, other.bg), surface: l(surface, other.surface), surface2: l(surface2, other.surface2),
      surface3: l(surface3, other.surface3), line: l(line, other.line), text: l(text, other.text),
      text2: l(text2, other.text2), muted: l(muted, other.muted), primary: l(primary, other.primary),
      primary2: l(primary2, other.primary2), onPrimary: l(onPrimary, other.onPrimary), accent: l(accent, other.accent),
      accentStrong: l(accentStrong, other.accentStrong), tile: l(tile, other.tile), success: l(success, other.success),
      warning: l(warning, other.warning), danger: l(danger, other.danger), info: l(info, other.info),
    );
  }
}

class BannerColors {
  const BannerColors(this.bg, this.text, this.ctaBg, this.ctaText, this.tag);
  final Color bg, text, ctaBg, ctaText, tag;
}

/// Spacing scale 4, 8, 12, 16, 20, 24 and corner radii (PRD 2.4).
abstract final class Gap {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 20.0, xxl = 24.0;
  static const side = 16.0;
}

abstract final class Radii {
  static const card = 10.0, nav = 14.0, input = 10.0, iconBtn = 8.0, smallBtn = 6.0, chip = 20.0;
}

extension AppColorsX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
}
