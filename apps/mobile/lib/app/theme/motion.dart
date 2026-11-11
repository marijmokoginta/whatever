import 'package:flutter/widgets.dart';

/// Central motion contract. No widget should invent its own durations.
abstract final class MotionTokens {
  /// Press feedback on mood cards and buttons.
  static const Duration press = Duration(milliseconds: 200);

  /// Small fades (icon morphs, content swaps).
  static const Duration fade = Duration(milliseconds: 250);

  /// Route enter (quote screen, crossfade on "Another").
  static const Duration enter = Duration(milliseconds: 350);

  /// Quote text entrance.
  static const Duration quote = Duration(milliseconds: 450);

  /// Longer editorial reveals, staggered actions.
  static const Duration slow = Duration(milliseconds: 500);
}

abstract final class MotionCurves {
  static const Curve standard = Curves.easeInOut;
  static const Curve enter = Curves.easeOutCubic;
  static const Curve exit = Curves.easeInCubic;
}

extension MotionScope on BuildContext {
  bool get disablesAnimations =>
      MediaQuery.maybeOf(this)?.disableAnimations ?? false;

  bool get usesAccessibleNavigation =>
      MediaQuery.maybeOf(this)?.accessibleNavigation ?? false;

  /// Reduced-motion or screen-reader navigation: collapse decorative motion.
  bool get prefersReducedMotion =>
      disablesAnimations || usesAccessibleNavigation;

  /// Collapses a duration to zero when the platform asks for reduced motion.
  Duration motionDuration(Duration duration) =>
      prefersReducedMotion ? Duration.zero : duration;
}
