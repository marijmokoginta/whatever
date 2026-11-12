import '../domain/quote.dart';

/// Cache contract used by the fetch service. Implementations must be
/// idempotent on `content_hash` (CONTRACTS §5).
abstract class QuoteCache {
  /// Persists [quote] and returns the canonical stored id. A re-fetched quote
  /// dedupes on content hash and keeps its original id, which is what
  /// translations attach to (CONTRACTS §10).
  Future<String> save(Quote quote);

  /// Random cached quote matching any category in [categories]; null when the
  /// pool has no match.
  Future<Quote?> randomForCategories(Set<String> categories);

  Future<Quote?> randomAny();
}
