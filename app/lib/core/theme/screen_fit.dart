import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'tokens.dart';

/// Makes every screen fit every phone and tablet:
/// * text is drawn a little smaller (compact), a touch more on narrow phones, while still following the
///   phone's own text-size setting up to 130 % (PRD 2.6);
/// * on a tablet or a phone turned sideways the app is a centred column of [maxWidth], so lines,
///   grids and buttons keep a comfortable size instead of stretching across the whole screen.
class ScreenFit extends StatelessWidget {
  const ScreenFit({super.key, required this.child});
  final Widget child;

  /// Widest the app's content gets (a big phone is about 430, a tablet 600 and up).
  static const maxWidth = 680.0;

  /// How much smaller than standard the app draws its text, for a screen [width] wide.
  static double compactFor(double width) => width < 350 ? .88 : (width < 600 ? .93 : 1.0);

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final user = mq.textScaler.scale(1).clamp(1.0, 1.3);
    final width = math.min(mq.size.width, maxWidth);
    final fitted = mq.copyWith(textScaler: TextScaler.linear(user * compactFor(width)));
    if (mq.size.width <= maxWidth) return MediaQuery(data: fitted, child: child);
    // wide screen: centre the app; the sides show the page colour
    final side = (mq.size.width - maxWidth) / 2;
    return ColoredBox(
      color: Theme.of(context).extension<AppColors>()?.bg ?? Colors.black,
      child: Center(
        child: SizedBox(
          width: maxWidth,
          child: MediaQuery(
            data: fitted.copyWith(
              size: Size(maxWidth, mq.size.height),
              padding: mq.padding.copyWith(left: math.max(0, mq.padding.left - side), right: math.max(0, mq.padding.right - side)),
              viewPadding: mq.viewPadding.copyWith(left: math.max(0, mq.viewPadding.left - side), right: math.max(0, mq.viewPadding.right - side)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Columns for a grid of tiles at least [minTile] wide in [width], between [min] and [max].
int gridColumns(double width, double minTile, {int min = 2, int max = 6}) =>
    (width / minTile).floor().clamp(min, max);
