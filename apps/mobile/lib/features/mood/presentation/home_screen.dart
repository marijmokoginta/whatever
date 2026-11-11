import 'package:flutter/material.dart';

import '../../../app/routes.dart';
import '../../../app/theme/colors.dart';
import '../../../app/theme/typography.dart';
import '../../../core/design_system/hairline_divider.dart';
import '../../../core/design_system/mood_card.dart';
import '../domain/mood_preset.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _openMood(BuildContext context, MoodPreset mood) {
    Navigator.of(context).pushNamed(AppRoutes.quote, arguments: mood);
  }

  @override
  Widget build(BuildContext context) {
    const palette = AppColors.neutral;
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    'whatever.',
                    style: AppType.serif(
                      size: 28,
                      weight: 600,
                      height: 1,
                      letterSpacing: -0.8,
                      color: palette.ink,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed(AppRoutes.settings),
                    tooltip: 'Settings',
                    icon: const Icon(Icons.tune_rounded, size: 20),
                    color: palette.ink,
                  ),
                ],
              ),
              const SizedBox(height: 44),
              Text(
                "What's the mood today?",
                style: AppType.serif(
                  size: 34,
                  weight: 600,
                  height: 1.15,
                  letterSpacing: -0.6,
                  color: palette.ink,
                ),
              ),
              const SizedBox(height: 30),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      for (final mood in MoodPreset.all) ...<Widget>[
                        MoodCard(
                          mood: mood,
                          palette: moodPaletteFor(mood.id),
                          onTap: () => _openMood(context, mood),
                        ),
                        if (mood != MoodPreset.all.last)
                          const SizedBox(height: 12),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              HairlineDivider(color: palette.hairline),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Text(
                    'QUOTES VIA API NINJAS',
                    style: AppType.sans(
                      size: 10,
                      weight: 700,
                      letterSpacing: 1.5,
                      color: palette.muted,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'v1.0',
                    style: AppType.sans(
                      size: 10,
                      letterSpacing: 1.2,
                      color: palette.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
