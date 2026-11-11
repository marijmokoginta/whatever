import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/theme/colors.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/typography.dart';
import '../../../app/routes.dart';
import '../../../core/design_system/app_button.dart';
import '../../../core/design_system/cached_badge.dart';
import '../../../core/design_system/icon_action_button.dart';
import '../../../core/design_system/mood_loop.dart';
import '../../../core/design_system/stagger_reveal.dart';
import '../../mood/domain/mood_preset.dart';
import '../application/quote_outcome.dart';
import '../application/quote_providers.dart';
import '../domain/quote.dart';
import '../domain/quote_failure.dart';

/// One quote screen for every mood, themed by the mood palette.
class QuoteScreen extends ConsumerStatefulWidget {
  const QuoteScreen({required this.mood, super.key});

  final MoodPreset mood;

  @override
  ConsumerState<QuoteScreen> createState() => _QuoteScreenState();
}

class _QuoteScreenState extends ConsumerState<QuoteScreen> {
  QuoteOutcome? _outcome;
  bool _refreshing = true;
  bool _copied = false;
  int _requestId = 0;
  Timer? _copyTimer;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  Future<void> _run() async {
    final requestId = ++_requestId;
    final outcome = await ref.read(quoteServiceProvider).next(widget.mood);
    if (!mounted || requestId != _requestId) return;
    setState(() {
      _outcome = outcome;
      _refreshing = false;
      _copied = false;
    });
  }

  Future<void> _another() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    await _run();
  }

  Future<void> _retry() async {
    if (_refreshing) return;
    setState(() {
      _outcome = null;
      _refreshing = true;
    });
    await _run();
  }

  Future<void> _copy(Quote quote) async {
    await Clipboard.setData(ClipboardData(text: quote.shareText));
    if (!mounted) return;
    HapticFeedback.selectionClick();
    _copyTimer?.cancel();
    setState(() => _copied = true);
    _copyTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _share(Quote quote) async {
    try {
      await SharePlus.instance.share(ShareParams(text: quote.shareText));
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sharing is unavailable here.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = moodPaletteFor(widget.mood.id);
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _TopBar(
                palette: palette,
                label: widget.mood.label,
                showProgress: _refreshing &&
                    (_outcome is QuoteFetched || _outcome is QuoteFromCache),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: AnimatedSwitcher(
                  duration: context.motionDuration(MotionTokens.enter),
                  switchInCurve: MotionCurves.enter,
                  switchOutCurve: MotionCurves.exit,
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      ...previous,
                      ?current,
                    ],
                  ),
                  child: _buildBody(palette),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(MoodPalette palette) {
    final outcome = _outcome;
    if (outcome == null) {
      return _LoadingView(
        key: const ValueKey<String>('loading'),
        mood: widget.mood,
        palette: palette,
      );
    }
    switch (outcome) {
      case QuoteFetched(:final quote):
        return _QuoteView(
          key: ValueKey<String>('quote-${quote.id}'),
          quote: quote,
          palette: palette,
          cached: false,
          copied: _copied,
          refreshing: _refreshing,
          onCopy: () => _copy(quote),
          onShare: () => _share(quote),
          onAnother: _another,
        );
      case QuoteFromCache(:final quote):
        return _QuoteView(
          key: ValueKey<String>('quote-${quote.id}'),
          quote: quote,
          palette: palette,
          cached: true,
          copied: _copied,
          refreshing: _refreshing,
          onCopy: () => _copy(quote),
          onShare: () => _share(quote),
          onAnother: _another,
        );
      case QuoteUnavailable(:final failure):
        return _UnavailableView(
          key: ValueKey<String>('unavailable-${failure.kind.name}'),
          failure: failure,
          palette: palette,
          refreshing: _refreshing,
          onRetry: _retry,
          onOpenSettings: () =>
              Navigator.of(context).pushNamed(AppRoutes.settings),
        );
    }
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.palette,
    required this.label,
    required this.showProgress,
  });

  final MoodPalette palette;
  final String label;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded, size: 20),
          color: palette.ink,
        ),
        const Spacer(),
        if (showProgress) ...<Widget>[
          MoodLoop(color: palette.accent, size: 16),
          const SizedBox(width: 10),
        ],
        Text(
          label,
          style: AppType.sans(
            size: 10,
            weight: 700,
            letterSpacing: 1.8,
            color: palette.accent,
          ),
        ),
      ],
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView({required this.mood, required this.palette, super.key});

  final MoodPreset mood;
  final MoodPalette palette;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          MoodLoop(color: palette.accent),
          const SizedBox(height: 30),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Text(
              mood.loadingCopy,
              textAlign: TextAlign.center,
              style: AppType.serif(
                size: 19,
                weight: 400,
                height: 1.45,
                letterSpacing: -0.2,
                color: palette.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuoteView extends StatelessWidget {
  const _QuoteView({
    required this.quote,
    required this.palette,
    required this.cached,
    required this.copied,
    required this.refreshing,
    required this.onCopy,
    required this.onShare,
    required this.onAnother,
    super.key,
  });

  final Quote quote;
  final MoodPalette palette;
  final bool cached;
  final bool copied;
  final bool refreshing;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final quoteSize = width < 380 ? 28.0 : 32.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            child: StaggerReveal(
              children: <Widget>[
                Text(
                  quote.content,
                  style: AppType.serif(
                    size: quoteSize,
                    weight: 500,
                    height: 1.28,
                    letterSpacing: -0.5,
                    color: palette.ink,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 26),
                  child: _Attribution(quote: quote, palette: palette),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        StaggerReveal(
          startIndex: 2,
          children: <Widget>[
            Row(
              children: <Widget>[
                IconActionButton(
                  icon: AnimatedSwitcher(
                    duration: context.motionDuration(MotionTokens.press),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Icon(
                      copied ? Icons.check_rounded : Icons.copy_rounded,
                      key: ValueKey<bool>(copied),
                    ),
                  ),
                  tooltip: copied ? 'Copied' : 'Copy quote',
                  color: copied ? palette.accent : palette.ink,
                  hairline: palette.hairline,
                  onPressed: onCopy,
                ),
                const SizedBox(width: 10),
                IconActionButton(
                  icon: const Icon(Icons.ios_share_rounded),
                  tooltip: 'Share quote',
                  color: palette.ink,
                  hairline: palette.hairline,
                  onPressed: onShare,
                ),
                const Spacer(),
                AppButton(
                  label: 'Another',
                  icon: Icons.refresh_rounded,
                  onPressed: refreshing ? null : onAnother,
                  palette: palette,
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _Attribution extends StatelessWidget {
  const _Attribution({required this.quote, required this.palette});

  final Quote quote;
  final MoodPalette palette;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(width: 26, height: 1, color: palette.accent),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                quote.authorLabel,
                style: AppType.sans(
                  size: 13,
                  weight: 600,
                  letterSpacing: 0.4,
                  color: palette.ink,
                ),
              ),
            ),
          ],
        ),
        if (quote.work != null) ...<Widget>[
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: 38),
            child: Text(
              quote.work!,
              style: AppType.serif(
                size: 14,
                height: 1.3,
                color: palette.muted,
              ).copyWith(fontStyle: FontStyle.italic),
            ),
          ),
        ],
        if (quote.source == QuoteSource.cache) ...<Widget>[
          const SizedBox(height: 18),
          CachedBadge(color: palette.accent),
        ],
      ],
    );
  }
}

class _UnavailableView extends StatelessWidget {
  const _UnavailableView({
    required this.failure,
    required this.palette,
    required this.refreshing,
    required this.onRetry,
    required this.onOpenSettings,
    super.key,
  });

  final QuoteFailure failure;
  final MoodPalette palette;
  final bool refreshing;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final copy = _UnavailableCopy.forKind(failure.kind);
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'NOTHING TO SHOW',
              style: AppType.sans(
                size: 10,
                weight: 700,
                letterSpacing: 1.5,
                color: palette.accent,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              copy.title,
              style: AppType.serif(
                size: 30,
                weight: 600,
                height: 1.15,
                letterSpacing: -0.5,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                copy.message,
                style: AppType.sans(
                  size: 14,
                  height: 1.55,
                  color: palette.muted,
                ),
              ),
            ),
            const SizedBox(height: 26),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                AppButton(
                  label: 'Try again',
                  icon: Icons.refresh_rounded,
                  onPressed: refreshing ? null : onRetry,
                  palette: palette,
                ),
                if (copy.keyIssue)
                  AppButton(
                    label: 'Open Settings',
                    variant: AppButtonVariant.ghost,
                    onPressed: onOpenSettings,
                    palette: palette,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _UnavailableCopy {
  const _UnavailableCopy({
    required this.title,
    required this.message,
    this.keyIssue = false,
  });

  final String title;
  final String message;
  final bool keyIssue;

  static _UnavailableCopy forKind(QuoteFailureKind kind) => switch (kind) {
        QuoteFailureKind.missingKey => const _UnavailableCopy(
            keyIssue: true,
            title: 'No key, no quotes.',
            message: 'Add your API Ninjas key in Settings. Until then there is '
                'nothing cached to fall back on.',
          ),
        QuoteFailureKind.invalidKey => const _UnavailableCopy(
            keyIssue: true,
            title: "That key didn't work.",
            message: 'The quote service rejected the key or your quota is '
                'used up. Check the key in Settings.',
          ),
        QuoteFailureKind.rateLimited => const _UnavailableCopy(
            title: 'Easy there.',
            message: 'The quote service is rate limiting. Give it a minute, '
                'then try again.',
          ),
        QuoteFailureKind.network => const _UnavailableCopy(
            title: "Can't reach the quotes.",
            message: 'The service is unreachable and the cache is empty. '
                'Check your connection and try again.',
          ),
        QuoteFailureKind.invalidPayload => const _UnavailableCopy(
            title: "That didn't parse.",
            message: 'The quote service sent something unreadable. Try again '
                'in a moment.',
          ),
      };
}
