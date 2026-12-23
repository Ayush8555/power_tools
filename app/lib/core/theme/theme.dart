import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

/// Fonts (PRD 2.3). Plex for text, Big Shoulders for headings, JetBrains Mono for codes.
/// Devanagari falls back to Mukta, Telugu to Hind Guntur (bundled, no network font loading).
const _scriptFallback = ['Mukta', 'HindGuntur'];

bool isIndicScript(Locale l) => (l.languageCode == 'hi' && l.scriptCode != 'Latn') || l.languageCode == 'te';

/// Headings are UPPERCASE in English and Hinglish only; Hindi/Telugu are never uppercased.
String headingCase(BuildContext context, String s) {
  final l = Localizations.localeOf(context);
  return isIndicScript(l) ? s : s.toUpperCase();
}

class AppType {
  AppType(this.c, this.locale);
  final AppColors c;
  final Locale locale;

  bool get _indic => isIndicScript(locale);
  bool get _telugu => locale.languageCode == 'te';
  String get _headFamily => !_indic ? 'BigShoulders' : (_telugu ? 'HindGuntur' : 'Mukta');
  FontWeight get _headWeight => _telugu ? FontWeight.w700 : FontWeight.w800;
  double? get _bodyHeight => _telugu ? 1.6 : null;

  TextStyle _head(double size, {double spacing = 0, double? height}) => TextStyle(
        fontFamily: _headFamily,
        fontFamilyFallback: _scriptFallback,
        fontSize: _indic ? size - 2 : size,
        fontWeight: _headWeight,
        letterSpacing: _indic ? 0 : spacing,
        height: _indic ? 1.3 : height,
        color: c.text,
      );

  TextStyle get appBarTitle => _head(21, spacing: 0.3).copyWith(color: c.onPrimary);
  TextStyle get section => _head(20);
  TextStyle get bannerHeadline => _head(23, height: 1.05);
  TextStyle get screenHeading => _head(26, height: 1.1);
  TextStyle get display => _head(32, height: 1.0);

  TextStyle body({double size = 14, FontWeight weight = FontWeight.w400, Color? color}) => TextStyle(
        fontFamily: 'Plex',
        fontFamilyFallback: _scriptFallback,
        fontSize: size,
        fontWeight: weight,
        height: _bodyHeight,
        color: color ?? c.text,
      );

  TextStyle get productName => body(size: 13, weight: FontWeight.w700).copyWith(height: 1.25);
  TextStyle get label => body(size: 12, weight: FontWeight.w500, color: c.muted);
  TextStyle get price => body(size: 15, weight: FontWeight.w700, color: c.accent);
  TextStyle get code => TextStyle(fontFamily: 'JetMono', fontSize: 12, fontWeight: FontWeight.w700, color: c.text, height: 1.2);
}

extension AppTypeX on BuildContext {
  AppType get t => AppType(Theme.of(this).extension<AppColors>()!, Localizations.localeOf(this));
}

ThemeData buildTheme(AppColors c, Brightness b, Locale locale) {
  final type = AppType(c, locale);
  final scheme = ColorScheme(
    brightness: b,
    primary: c.primary,
    onPrimary: c.onPrimary,
    secondary: c.accent,
    onSecondary: c.onPrimary,
    error: c.danger,
    onError: c.onPrimary,
    surface: c.surface,
    onSurface: c.text,
    surfaceContainerHighest: c.surface2,
    outline: c.line,
    outlineVariant: c.line,
    shadow: Colors.transparent,
    surfaceTint: Colors.transparent,
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(Radii.input),
    borderSide: BorderSide(color: c.line),
  );
  return ThemeData(
    useMaterial3: true,
    floatingActionButtonTheme: const FloatingActionButtonThemeData(elevation: 2, focusElevation: 2, hoverElevation: 3, highlightElevation: 3),
    brightness: b,
    colorScheme: scheme,
    // a little tighter everywhere: buttons, list rows, check boxes, icon buttons
    visualDensity: const VisualDensity(horizontal: -1, vertical: -1),
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    fontFamily: 'Plex',
    fontFamilyFallback: _scriptFallback,
    extensions: [c],
    // the plain ripple: it shows at once and costs less than the sparkle
    splashFactory: InkRipple.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: QuickPageTransitions(),
    }),
    highlightColor: c.surface3.withValues(alpha: .5),
    splashColor: c.surface3.withValues(alpha: .6),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    textTheme: TextTheme(
      bodyLarge: type.body(size: 15),
      bodyMedium: type.body(),
      bodySmall: type.body(size: 12, color: c.text2),
      titleMedium: type.body(size: 15, weight: FontWeight.w600),
      titleSmall: type.body(size: 14, weight: FontWeight.w600),
      labelLarge: type.body(size: 15, weight: FontWeight.w700),
      labelMedium: type.label,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.primary,
      foregroundColor: c.onPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 52,
      centerTitle: false,
      titleTextStyle: type.appBarTitle,
      systemOverlayStyle: _overlay(c, b, onPrimaryBar: true),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: type.body(color: c.muted),
      labelStyle: type.body(color: c.text2),
      floatingLabelStyle: type.body(color: c.text, weight: FontWeight.w600),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: BorderSide(color: c.text, width: 1.4)),
      errorBorder: border.copyWith(borderSide: BorderSide(color: c.danger)),
      focusedErrorBorder: border.copyWith(borderSide: BorderSide(color: c.danger, width: 1.4)),
      errorStyle: type.body(size: 12, color: c.danger),
      errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        disabledBackgroundColor: c.surface3,
        disabledForegroundColor: c.muted,
        minimumSize: const Size(44, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.input)),
        textStyle: type.body(size: 15, weight: FontWeight.w700),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        side: BorderSide(color: c.line),
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.input)),
        textStyle: type.body(size: 14, weight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.accent,
        minimumSize: const Size(44, 44),
        textStyle: type.body(size: 14, weight: FontWeight.w600),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.primary : Colors.transparent),
      checkColor: WidgetStatePropertyAll(c.onPrimary),
      side: BorderSide(color: c.muted, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStatePropertyAll(c.primary)),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.onPrimary : c.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? c.primary : c.surface2),
      trackOutlineColor: WidgetStatePropertyAll(c.line),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accent, linearTrackColor: c.surface3, circularTrackColor: c.surface3),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.primary,
      contentTextStyle: type.body(color: c.onPrimary, weight: FontWeight.w500),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
      actionTextColor: c.accentStrong,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
      titleTextStyle: type.body(size: 18, weight: FontWeight.w700),
      contentTextStyle: type.body(color: c.text2),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.nav))),
      showDragHandle: true,
      dragHandleColor: c.surface3,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: c.text,
      unselectedLabelColor: c.muted,
      labelStyle: type.body(size: 15, weight: FontWeight.w700),
      unselectedLabelStyle: type.body(size: 15, weight: FontWeight.w500),
      indicatorColor: c.accent,
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: c.line,
    ),
    listTileTheme: ListTileThemeData(iconColor: c.text2, textColor: c.text, minVerticalPadding: 8),
    iconTheme: IconThemeData(color: c.text, size: 20),
    popupMenuTheme: PopupMenuThemeData(color: c.surface, surfaceTintColor: Colors.transparent),
    datePickerTheme: DatePickerThemeData(backgroundColor: c.surface, surfaceTintColor: Colors.transparent),
  );
}

SystemUiOverlayStyle _overlay(AppColors c, Brightness b, {bool onPrimaryBar = false}) {
  // App bar is dark in light theme and light in dark theme, so the status bar icons follow that.
  final darkBar = b == Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: c.primary,
    statusBarIconBrightness: darkBar ? Brightness.light : Brightness.dark,
    statusBarBrightness: darkBar ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: c.surface,
    systemNavigationBarIconBrightness: b == Brightness.light ? Brightness.dark : Brightness.light,
  );
}

/// Status bar style for screens without an app bar (sign in, home header).
SystemUiOverlayStyle plainOverlay(AppColors c, Brightness b) => SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: b == Brightness.light ? Brightness.dark : Brightness.light,
      statusBarBrightness: b,
      systemNavigationBarColor: c.surface,
      systemNavigationBarIconBrightness: b == Brightness.light ? Brightness.dark : Brightness.light,
    );


/// A short slide-and-fade between pages (about a fifth of a second), so a tap opens the next page at once.
class QuickPageTransitions extends PageTransitionsBuilder {
  const QuickPageTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 210);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 180);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final inCurve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return SlideTransition(
      position: Tween(begin: const Offset(.06, 0), end: Offset.zero).animate(inCurve),
      child: FadeTransition(opacity: inCurve, child: child),
    );
  }
}
