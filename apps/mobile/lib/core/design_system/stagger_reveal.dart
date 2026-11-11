import 'package:flutter/material.dart';

import '../../app/theme/motion.dart';

/// Entrance choreography for the quote screen: quote → author → actions.
/// Collapses to instant under reduced motion and never gates fetching.
class StaggerReveal extends StatefulWidget {
  const StaggerReveal({
    required this.children,
    this.animate = true,
    this.startIndex = 0,
    super.key,
  });

  final List<Widget> children;
  final bool animate;

  /// Offsets every child into the stagger timeline; used to delay the footer.
  final int startIndex;

  @override
  State<StaggerReveal> createState() => _StaggerRevealState();
}

class _StaggerRevealState extends State<StaggerReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: MotionTokens.quote + MotionTokens.fade,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.disablesAnimations && !_controller.isCompleted) {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _slot(int index, Widget child) {
    final slot = widget.startIndex + index;
    final start = slot == 0 ? 0.0 : (slot == 1 ? 0.36 : 0.64);
    final end = slot == 0 ? 0.64 : (slot == 1 ? 0.79 : 0.95);
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, end, curve: MotionCurves.enter),
    );
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.12),
          end: Offset.zero,
        ).animate(curve),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < widget.children.length; i++)
          _slot(i, widget.children[i]),
      ],
    );
  }
}
