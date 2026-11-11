import 'package:flutter/material.dart';

import '../features/mood/domain/mood_preset.dart';
import '../features/mood/presentation/home_screen.dart';
import '../features/quote/presentation/quote_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import 'routes.dart';
import 'theme/motion.dart';

Route<dynamic>? generateRoute(RouteSettings settings) {
  switch (settings.name) {
    case AppRoutes.quote:
      final mood = settings.arguments;
      if (mood is MoodPreset) {
        return _fadeSlide(
          settings: settings,
          duration: MotionTokens.enter,
          offset: const Offset(0, 0.035),
          builder: (_) => QuoteScreen(mood: mood),
        );
      }
      return _fadeSlide(settings: settings, builder: (_) => const HomeScreen());
    case AppRoutes.settings:
      return _fadeSlide(
        settings: settings,
        duration: MotionTokens.fade,
        offset: const Offset(0, 0.03),
        builder: (_) => const SettingsScreen(),
      );
    case AppRoutes.home:
    default:
      return _fadeSlide(
        settings: settings,
        duration: MotionTokens.fade,
        offset: Offset.zero,
        builder: (_) => const HomeScreen(),
      );
  }
}

/// Fade + slight slide route with a shorter exit. Durations collapse when the
/// OS disables animations.
PageRouteBuilder<dynamic> _fadeSlide({
  required RouteSettings settings,
  required WidgetBuilder builder,
  Duration duration = MotionTokens.fade,
  Offset offset = const Offset(0, 0.03),
}) {
  return PageRouteBuilder<dynamic>(
    settings: settings,
    transitionDuration: _resolvedDuration(duration),
    reverseTransitionDuration: _resolvedDuration(MotionTokens.fade),
    pageBuilder: (context, animation, secondaryAnimation) => builder(context),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (context.prefersReducedMotion) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: MotionCurves.enter,
        reverseCurve: MotionCurves.exit,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(begin: offset, end: Offset.zero)
              .animate(curved),
          child: child,
        ),
      );
    },
  );
}

Duration _resolvedDuration(Duration duration) {
  final features =
      WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
  final reduced = features.disableAnimations || features.accessibleNavigation;
  return reduced ? Duration.zero : duration;
}
