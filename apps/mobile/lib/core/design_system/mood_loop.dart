import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/motion.dart';

/// Lightweight, mood-coloured looping loader. Not a spinner, and it stops
/// entirely when the platform asks for reduced motion or accessible
/// navigation.
class MoodLoop extends StatefulWidget {
  const MoodLoop({required this.color, this.size = 76, super.key});

  final Color color;
  final double size;

  @override
  State<MoodLoop> createState() => _MoodLoopState();
}

class _MoodLoopState extends State<MoodLoop>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = context.prefersReducedMotion;
    if (reduced) {
      _controller?.dispose();
      _controller = null;
      return;
    }
    _controller ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return CustomPaint(
        size: Size.square(widget.size),
        painter: _MoodLoopPainter(progress: 0, color: widget.color),
      );
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => CustomPaint(
        size: Size.square(widget.size),
        painter: _MoodLoopPainter(
          progress: controller.value,
          color: widget.color,
        ),
      ),
    );
  }
}

class _MoodLoopPainter extends CustomPainter {
  const _MoodLoopPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final baseRadius = size.shortestSide / 2 - 4;
    final angle = progress * 2 * math.pi;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < 3; i++) {
      final radius = baseRadius * (1 - i * 0.26);
      final rect = Rect.fromCircle(center: center, radius: radius);
      paint
        ..strokeWidth = 1.1 + (2 - i) * 0.35
        ..color = color.withValues(alpha: 0.26 + i * 0.18);
      canvas.drawArc(
        rect,
        angle * (i.isEven ? 1 : -1) + i * 1.9,
        math.pi * (1.1 - i * 0.18),
        false,
        paint,
      );
    }

    final dot = Paint()..color = color.withValues(alpha: 0.85);
    final dotRadius = 1.6 + 1.4 * (0.5 + 0.5 * math.sin(angle * 2));
    canvas.drawCircle(center, dotRadius, dot);
  }

  @override
  bool shouldRepaint(_MoodLoopPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
