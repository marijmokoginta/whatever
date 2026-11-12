import '../domain/quote.dart';
import '../domain/quote_failure.dart';
import '../domain/translation.dart';

sealed class QuoteOutcome {
  const QuoteOutcome();
}

/// A quote with an optional translation. The original renders immediately;
/// [translationPending] only records that a translation may still arrive.
sealed class QuoteShown extends QuoteOutcome {
  const QuoteShown(
    this.quote, {
    this.translation,
    this.translationPending = false,
  });

  final Quote quote;
  final Translation? translation;
  final bool translationPending;

  /// Keeps the same variant (fresh vs cached) while swapping the translation.
  QuoteShown withTranslation(Translation? value);

  /// Drops any translation and waits for a new one in another language.
  QuoteShown asPending();

  String get shareText =>
      quote.shareText(translatedContent: translation?.content);
}

final class QuoteFetched extends QuoteShown {
  const QuoteFetched(
    super.quote, {
    super.translation,
    super.translationPending,
  });

  @override
  QuoteFetched withTranslation(Translation? value) => QuoteFetched(
        quote,
        translation: value,
        translationPending: false,
      );

  @override
  QuoteFetched asPending() => QuoteFetched(
        quote,
        translationPending: true,
      );
}

final class QuoteFromCache extends QuoteShown {
  const QuoteFromCache(
    super.quote, {
    super.translation,
    super.translationPending,
  });

  @override
  QuoteFromCache withTranslation(Translation? value) => QuoteFromCache(
        quote,
        translation: value,
        translationPending: false,
      );

  @override
  QuoteFromCache asPending() => QuoteFromCache(
        quote,
        translationPending: true,
      );
}

/// No quote and no usable cache. [failure] explains why in actionable copy.
final class QuoteUnavailable extends QuoteOutcome {
  const QuoteUnavailable(this.failure);

  final QuoteFailure failure;
}
