import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Motion tokens aligned with motion-design-skill and reduced-motion rules.
class AppMotion {
  const AppMotion._();

  static const Duration capsuleGlideDuration = Duration(milliseconds: 260);
  static const Duration enterDuration = Duration(milliseconds: 260);
  static const Duration exitDuration = Duration(milliseconds: 180);
  static const Duration microDuration = Duration(milliseconds: 150);
  static const Duration staggerStep = Duration(milliseconds: 55);
  static const Duration staggerCap = Duration(milliseconds: 440);

  /// Directional curves: never use linear curves for spatial motion.
  static const Curve decelerateCurve = Curves.easeOutCubic;
  static const Curve accelerateCurve = Curves.easeInCubic;
  static const Curve standardCurve = Curves.easeInOutCubic;

  static bool isReducedMotion(BuildContext context) {
    return MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  static Duration resolveDuration(BuildContext context, Duration base) {
    return isReducedMotion(context) ? Duration.zero : base;
  }

  static Duration staggerDelay(BuildContext context, int index) {
    if (isReducedMotion(context) || index <= 0) {
      return Duration.zero;
    }
    final ms = math.min(
      index * staggerStep.inMilliseconds,
      staggerCap.inMilliseconds,
    );
    return Duration(milliseconds: ms);
  }
}
