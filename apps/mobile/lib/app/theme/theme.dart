import 'package:flutter/material.dart';

import 'colors.dart';
import 'typography.dart';

ThemeData buildAppTheme() {
  const palette = AppColors.neutral;
  final scheme = ColorScheme.fromSeed(
    seedColor: palette.accent,
    brightness: Brightness.light,
    surface: palette.surface,
  ).copyWith(
    primary: palette.accent,
    onPrimary: palette.surface,
    secondary: palette.ink,
    onSecondary: palette.surface,
    onSurface: palette.ink,
    outline: palette.hairline,
  );

  final textTheme = TextTheme(
    bodyLarge: AppType.sans(size: 16, color: palette.ink),
    bodyMedium: AppType.sans(size: 14, color: palette.ink),
    bodySmall: AppType.sans(size: 12, color: palette.muted),
    labelLarge: AppType.sans(size: 14, weight: 600, color: palette.ink),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.background,
    fontFamily: AppType.sansFamily,
    textTheme: textTheme,
    splashFactory: InkRipple.splashFactory,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: AppType.sans(size: 14, color: palette.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: palette.hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: palette.hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: palette.accent, width: 1.4),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: palette.ink,
      contentTextStyle: AppType.sans(size: 14, color: palette.surface),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
