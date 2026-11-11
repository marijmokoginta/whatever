import 'dart:math';

import '../../../core/network/ninjas_client.dart';
import '../../../core/storage/api_key_store.dart';
import '../../mood/domain/mood_preset.dart';
import '../data/quote_cache.dart';
import '../domain/quote.dart';
import '../domain/quote_failure.dart';
import 'quote_outcome.dart';

/// Fetch orchestration (CONTRACTS §4): no key → no network call; provider
/// failure → mood cache → any cache → explicit unavailable state.
class QuoteService {
  QuoteService({
    required QuoteSourceClient client,
    required QuoteCache cache,
    required ApiKeyStore keyStore,
    Random? random,
  })  : _client = client,
        _cache = cache,
        _keyStore = keyStore,
        _random = random ?? Random();

  final QuoteSourceClient _client;
  final QuoteCache _cache;
  final ApiKeyStore _keyStore;
  final Random _random;

  Future<QuoteOutcome> next(MoodPreset mood) async {
    final apiKey = await _readKey();
    if (apiKey == null) {
      return _fallback(mood, const QuoteFailure(QuoteFailureKind.missingKey));
    }
    if (mood.categories.isEmpty) {
      return _fallback(
        mood,
        const QuoteFailure(QuoteFailureKind.invalidPayload),
      );
    }

    final category = mood.categories[_random.nextInt(mood.categories.length)];
    try {
      final quote = await _client.fetch(apiKey: apiKey, category: category);
      await _trySave(quote);
      return QuoteFetched(quote);
    } on QuoteFailure catch (failure) {
      return _fallback(mood, failure);
    } on Object {
      return _fallback(mood, const QuoteFailure(QuoteFailureKind.network));
    }
  }

  Future<String?> _readKey() async {
    try {
      return await _keyStore.read();
    } on Object {
      return null;
    }
  }

  Future<void> _trySave(Quote quote) async {
    try {
      await _cache.save(quote);
    } on Object {
      return;
    }
  }

  Future<QuoteOutcome> _fallback(MoodPreset mood, QuoteFailure failure) async {
    Quote? cached;
    try {
      cached = await _cache.randomForCategories(mood.categories.toSet()) ??
          await _cache.randomAny();
    } on Object {
      cached = null;
    }
    if (cached != null) return QuoteFromCache(cached);
    return QuoteUnavailable(failure);
  }
}
