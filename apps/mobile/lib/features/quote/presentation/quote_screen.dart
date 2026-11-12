import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/routes.dart';
import '../../../app/theme/colors.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/typography.dart';
import '../../../core/design_system/app_button.dart';
import '../../../core/design_system/cached_badge.dart';
import '../../../core/design_system/hairline_divider.dart';
import '../../../core/design_system/icon_action_button.dart';
import '../../../core/design_system/mood_loop.dart';
import '../../../core/design_system/stagger_reveal.dart';
import '../../mood/domain/mood_preset.dart';
import '../application/quote_outcome.dart';
import '../application/quote_providers.dart';
import '../domain/quote.dart';
import '../domain/quote_failure.dart';
import '../domain/translation.dart';
import '../domain/translation_language.dart';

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
  TranslationLanguage? _language;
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
    final service = ref.read(quoteServiceProvider);
    final outcome = await service.next(widget.mood);
    if (!mounted || requestId != _requestId) return;
    setState(() {
      _outcome = outcome;
      _refreshing = false;
      _copied = false;
    });
    if (outcome is! QuoteShown) return;
    _language ??= await service.targetLanguage();
    if (!mounted || requestId != _requestId) return;
    await _resolveTranslation(requestId, outcome);
  }

  /// Second phase: the original is already on screen, the translation grows
  /// in when it arrives (CONTRACTS §12.1).
  Future<void> _resolveTranslation(int requestId, QuoteOutcome outcome) async {
    final resolved =
        await ref.read(quoteServiceProvider).resolveTranslation(outcome);
    if (!mounted || requestId != _requestId) return;
    setState(() => _outcome = resolved);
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

  /// Language changed while a quote is displayed: drop the translation in the
  /// old language and resolve again, never showing a stale language.
  void _onLanguageChanged(
    AsyncValue<TranslationLanguage>? previous,
    AsyncValue<TranslationLanguage> next,
  ) {
    final language = next.value;
    if (language == null) return;
    if (previous == null) {
      _language = language;
      return;
    }
    if (_language == language) return;
    _language = language;

    final current = _outcome;
    if (_refreshing || current is! QuoteShown) return;
    if (current.translation?.targetLanguage == language.code) return;

    final requestId = ++_requestId;
    final pending = current.asPending();
    setState(() {
      _outcome = pending;
      _copied = false;
    });
    unawaited(_resolveTranslation(requestId, pending));
  }

  Future<void> _copy(QuoteShown shown) async {
    await Clipboard.setData(ClipboardData(text: shown.shareText));
    if (!mounted) return;
    HapticFeedback.selectionClick();
    _copyTimer?.cancel();
    setState(() => _copied = true);
    _copyTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _share(QuoteShown shown) async {
    try {
      await SharePlus.instance.share(ShareParams(text: shown.shareText));
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sharing is unavailable here.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<TranslationLanguage>>(
      targetLanguageProvider,
      _onLanguageChanged,
    );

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
      case QuoteShown():
        return _QuoteView(
          key: ValueKey<String>('quote-${outcome.quote.id}'),
          shown: outcome,
          palette: palette,
          copied: _copied,
          refreshing: _refreshing,
          onCopy: () => _copy(outcome),
          onShare: () => _share(outcome),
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
    required this.shown,
    required this.palette,
    required this.copied,
    required this.refreshing,
    required this.onCopy,
    required this.onShare,
    required this.onAnother,
    super.key,
  });

  final QuoteShown shown;
  final MoodPalette palette;
  final bool copied;
  final bool refreshing;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    final quote = shown.quote;
    final translation = shown.translation;
    final width = MediaQuery.sizeOf(context).width;
    final quoteSize = width < 380 ? 28.0 : 32.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                StaggerReveal(
                  children: <Widget>[
                    Text(
                      quote.content,
                      style: AppType.serif(
                        size: quoteSize,
                        weight: 500,
                        height: 1.35,
                        letterSpacing: -0.5,
                        color: palette.ink,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 22),
                      child: _Attribution(quote: quote, palette: palette),
                    ),
                  ],
                ),
                _TranslationReveal(
                  translation: translation,
                  palette: palette,
                ),
                if (quote.source == QuoteSource.cache)
                  Padding(
                    padding: const EdgeInsets.only(top: 22),
                    child: CachedBadge(color: palette.accent),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        StaggerReveal(
          startIndex: 2,
          children: <Widget>[
            LayoutBuilder(
              builder: (context, constraints) {
                final scaledLabel =
                    MediaQuery.textScalerOf(context).scale(14);
                final stacked =
                    constraints.maxWidth < 310 || scaledLabel >= 18;
                final copyButton = IconActionButton(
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
                );
                final shareButton = IconActionButton(
                  icon: const Icon(Icons.ios_share_rounded),
                  tooltip: 'Share quote',
                  color: palette.ink,
                  hairline: palette.hairline,
                  onPressed: onShare,
                );
                final anotherButton = AppButton(
                  label: 'Another',
                  icon: Icons.refresh_rounded,
                  onPressed: refreshing ? null : onAnother,
                  palette: palette,
                );

                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          copyButton,
                          const SizedBox(width: 10),
                          shareButton,
                        ],
                      ),
                      const SizedBox(height: 12),
                      anotherButton,
                    ],
                  );
                }

                return Row(
                  children: <Widget>[
                    copyButton,
                    const SizedBox(width: 10),
                    shareButton,
                    const Spacer(),
                    anotherButton,
                  ],
                );
              },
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
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          '— ${quote.authorLabel}',
          textAlign: TextAlign.right,
          style: AppType.sans(
            size: 13,
            weight: 600,
            letterSpacing: 0.4,
            color: palette.ink,
          ),
        ),
        if (quote.work != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            quote.work!,
            textAlign: TextAlign.right,
            style: AppType.serif(
              size: 14,
              height: 1.3,
              color: palette.muted,
            ).copyWith(fontStyle: FontStyle.italic),
          ),
        ],
      ],
    );
  }
}

/// Translation is additive content: no label, no reserved space, nothing at
/// all when absent. It fades in and the page grows beneath the original.
class _TranslationReveal extends StatelessWidget {
  const _TranslationReveal({required this.translation, required this.palette});

  final Translation? translation;
  final MoodPalette palette;

  @override
  Widget build(BuildContext context) {
    final duration = context.motionDuration(MotionTokens.fade);
    final current = translation;

    return AnimatedSize(
      duration: duration,
      curve: MotionCurves.enter,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: MotionCurves.enter,
        switchOutCurve: MotionCurves.exit,
        child: current == null
            ? const SizedBox.shrink(
                key: ValueKey<String>('translation-none'),
              )
            : Padding(
                key: ValueKey<String>(
                  'translation-${current.quoteId}-${current.targetLanguage}',
                ),
                padding: const EdgeInsets.only(top: 26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    HairlineDivider(
                      color: palette.muted.withValues(alpha: 0.28),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      current.content,
                      style: AppType.serif(
                        size: 19,
                        weight: 400,
                        height: 1.55,
                        letterSpacing: -0.15,
                        color: palette.muted,
                      ).copyWith(fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
              ),
      ),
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
