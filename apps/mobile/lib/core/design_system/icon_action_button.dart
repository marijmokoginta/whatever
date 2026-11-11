import 'package:flutter/material.dart';

/// Icon-sized ghost action (copy, share). Keeps the footer compact while
/// staying a 48x48 touch target with a tooltip.
class IconActionButton extends StatelessWidget {
  const IconActionButton({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.hairline,
    this.onPressed,
    super.key,
  });

  final Widget icon;
  final String tooltip;
  final Color color;
  final Color hairline;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: hairline),
            ),
            child: IconTheme(
              data: IconThemeData(size: 18, color: color),
              child: icon,
            ),
          ),
        ),
      ),
    );
  }
}
