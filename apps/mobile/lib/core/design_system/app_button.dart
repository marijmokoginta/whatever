import 'package:flutter/material.dart';

import '../../app/theme/colors.dart';
import '../../app/theme/typography.dart';

enum AppButtonVariant { primary, ghost }

/// Shared button primitive. Colors are injected from the active mood palette
/// so one component serves every screen.
class AppButton extends StatelessWidget {
  const AppButton({
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.primary,
    this.palette = AppColors.neutral,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;
  final MoodPalette palette;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final isPrimary = variant == AppButtonVariant.primary;
    final foreground = isPrimary ? palette.background : palette.ink;
    final background = isPrimary ? palette.accent : Colors.transparent;

    return Material(
      color: enabled ? background : background.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isPrimary ? Colors.transparent : palette.hairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(
                  icon,
                  size: 17,
                  color: enabled
                      ? foreground
                      : foreground.withValues(alpha: 0.45),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: AppType.sans(
                  size: 14,
                  weight: 600,
                  letterSpacing: 0.2,
                  color: enabled
                      ? foreground
                      : foreground.withValues(alpha: 0.45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
