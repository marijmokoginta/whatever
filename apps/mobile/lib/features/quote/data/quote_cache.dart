import '../domain/quote.dart';

/// Cache contract used by the fetch service. Implementations must be
/// idempotent on `content_hash` (CONTRACTS §5).
abstract class QuoteCache {
  Future<void> save(Quote quote);

  /// Random cached quote matching any category in [categories]; null when the
  /// pool has no match.
  Future<Quote?> randomForCategories(Set<String> categories);

  Future<Quote?> randomAny();
}
