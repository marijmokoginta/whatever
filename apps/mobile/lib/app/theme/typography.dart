import 'package:flutter/material.dart';

/// Playfair Display is the editorial voice (quotes, headlines);
/// Manrope is the UI voice. Both are variable fonts, so weight is expressed
/// through `fontVariations` instead of synthetic bold.
abstract final class AppType {
  static const String serifFamily = 'PlayfairDisplay';
  static const String sansFamily = 'Manrope';

  static TextStyle serif({
    required double size,
    double weight = 400,
    double height = 1.2,
    double letterSpacing = -0.4,
    Color? color,
  }) =>
      TextStyle(
        fontFamily: serifFamily,
        fontSize: size,
        height: height,
        letterSpacing: letterSpacing,
        color: color,
        fontVariations: <FontVariation>[FontVariation('wght', weight)],
      );

  static TextStyle sans({
    required double size,
    double weight = 400,
    double height = 1.4,
    double letterSpacing = 0,
    Color? color,
  }) =>
      TextStyle(
        fontFamily: sansFamily,
        fontSize: size,
        height: height,
        letterSpacing: letterSpacing,
        color: color,
        fontVariations: <FontVariation>[FontVariation('wght', weight)],
      );
}
