import 'package:flutter/material.dart';

import '../../app/theme/typography.dart';

/// Explicit provenance marker. Cached quotes are never presented as fresh
/// (CONTRACTS §1/§9).
class CachedBadge extends StatelessWidget {
  const CachedBadge({required this.color, super.key});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Offline, from cache',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          border: Border.all(color: color.withValues(alpha: 0.55)),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(
          'OFFLINE · CACHED',
          style: AppType.sans(
            size: 10,
            weight: 700,
            letterSpacing: 1.4,
            height: 1.1,
            color: color,
          ),
        ),
      ),
    );
  }
}
