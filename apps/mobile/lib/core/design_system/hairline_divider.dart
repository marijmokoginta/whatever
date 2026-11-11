import 'package:flutter/material.dart';

/// Shared hairline rule used across editorial screens.
class HairlineDivider extends StatelessWidget {
  const HairlineDivider({required this.color, this.indent = 0, super.key});

  final Color color;
  final double indent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Container(height: 1, color: color),
    );
  }
}
