import 'package:flutter/painting.dart';

/// Mood palettes are the design, not a dark-mode theme: they never
/// auto-invert. Each one keeps AA contrast for body copy and accent labels.
class MoodPalette {
  const MoodPalette({
    required this.background,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.hairline,
  });

  final Color background;
  final Color surface;
  final Color ink;
  final Color muted;
  final Color accent;
  final Color hairline;
}

abstract final class AppColors {
  /// Neutral editorial canvas for home and settings.
  static const MoodPalette neutral = MoodPalette(
    background: Color(0xFFF1ECE2),
    surface: Color(0xFFFAF6EE),
    ink: Color(0xFF171512),
    muted: Color(0xFF5F5A51),
    accent: Color(0xFF7A4B51),
    hairline: Color(0xFFD5CCBC),
  );

  /// Charcoal + muted burgundy.
  static const MoodPalette fuck = MoodPalette(
    background: Color(0xFF191614),
    surface: Color(0xFF231F1B),
    ink: Color(0xFFF2ECE4),
    muted: Color(0xFFB7ABA0),
    accent: Color(0xFFD08A91),
    hairline: Color(0xFF3A332D),
  );

  /// Warm cream + sage green.
  static const MoodPalette thankGod = MoodPalette(
    background: Color(0xFFF3EEDF),
    surface: Color(0xFFFBF7ED),
    ink: Color(0xFF2A2C25),
    muted: Color(0xFF5B6153),
    accent: Color(0xFF47603F),
    hairline: Color(0xFFDAD2BE),
  );

  /// Blue + lavender.
  static const MoodPalette guessWhat = MoodPalette(
    background: Color(0xFF171F33),
    surface: Color(0xFF202A42),
    ink: Color(0xFFEFEDF7),
    muted: Color(0xFFADA8C4),
    accent: Color(0xFFBCAAF2),
    hairline: Color(0xFF333F5C),
  );
}

MoodPalette moodPaletteFor(String moodId) => switch (moodId) {
      'fuck' => AppColors.fuck,
      'thank_god' => AppColors.thankGod,
      'guess_what' => AppColors.guessWhat,
      _ => AppColors.neutral,
    };
