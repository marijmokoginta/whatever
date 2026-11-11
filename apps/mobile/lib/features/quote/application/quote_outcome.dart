import '../domain/quote.dart';
import '../domain/quote_failure.dart';

sealed class QuoteOutcome {
  const QuoteOutcome();
}

final class QuoteFetched extends QuoteOutcome {
  const QuoteFetched(this.quote);

  final Quote quote;
}

final class QuoteFromCache extends QuoteOutcome {
  const QuoteFromCache(this.quote);

  final Quote quote;
}

/// No quote and no usable cache. [failure] explains why in actionable copy.
final class QuoteUnavailable extends QuoteOutcome {
  const QuoteUnavailable(this.failure);

  final QuoteFailure failure;
}
