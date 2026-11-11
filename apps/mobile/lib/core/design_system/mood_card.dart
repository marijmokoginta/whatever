import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/colors.dart';
import '../../app/theme/motion.dart';
import '../../app/theme/typography.dart';
import '../../features/mood/domain/mood_preset.dart';

/// Mood entry point. The whole card is the target: press scales it down,
/// gives a light haptic, then navigates.
class MoodCard extends StatefulWidget {
  const MoodCard({
    required this.mood,
    required this.palette,
    required this.onTap,
    super.key,
  });

  final MoodPreset mood;
  final MoodPalette palette;
  final VoidCallback onTap;

  @override
  State<MoodCard> createState() => _MoodCardState();
}

class _MoodCardState extends State<MoodCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  void _handleTap() {
    HapticFeedback.selectionClick();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    return AnimatedScale(
      scale: _pressed ? 0.97 : 1,
      duration: context.motionDuration(MotionTokens.press),
      curve: MotionCurves.standard,
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: _handleTap,
          onTapDown: (_) => _setPressed(true),
          onTapCancel: () => _setPressed(false),
          onTapUp: (_) => _setPressed(false),
          borderRadius: BorderRadius.circular(14),
          child: Semantics(
            button: true,
            label: '${widget.mood.label}. ${widget.mood.description}',
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.hairline),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          widget.mood.label,
                          style: AppType.serif(
                            size: 24,
                            weight: 600,
                            height: 1.1,
                            letterSpacing: 0.2,
                            color: palette.ink,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          widget.mood.description,
                          style: AppType.sans(
                            size: 14,
                            color: palette.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Icon(
                    Icons.north_east_rounded,
                    size: 19,
                    color: palette.accent,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
