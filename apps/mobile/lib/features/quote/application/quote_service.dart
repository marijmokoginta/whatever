import 'dart:math';

import '../../../core/network/ninjas_client.dart';
import '../../../core/storage/credential_store.dart';
import '../../mood/domain/mood_preset.dart';
import '../data/quote_cache.dart';
import '../domain/quote.dart';
import '../domain/quote_failure.dart';
import '../domain/translation_language.dart';
import 'quote_outcome.dart';
import 'translation_service.dart';

/// Fetch orchestration (CONTRACTS §4): no key → no network call; provider
/// failure → mood cache → any cache → explicit unavailable state.
///
/// Translation is two-phase (CONTRACTS §12): [next] returns the original
/// immediately and [resolveTranslation] fills in the translation later.
class QuoteService {
  QuoteService({
    required QuoteSourceClient client,
    required QuoteCache cache,
    required CredentialStore credentials,
    required TranslationService translation,
    Random? random,
  })  : _client = client,
        _cache = cache,
        _credentials = credentials,
        _translation = translation,
        _random = random ?? Random();

  final QuoteSourceClient _client;
  final QuoteCache _cache;
  final CredentialStore _credentials;
  final TranslationService _translation;
  final Random _random;

  Future<QuoteOutcome> next(MoodPreset mood) async {
    final outcome = await _nextOriginal(mood);
    if (outcome is! QuoteShown) return outcome;
    final language = await targetLanguage();
    if (language == TranslationLanguage.sourceLanguage) return outcome;
    return outcome.asPending();
  }

  /// Re-resolves the translation for an already-shown quote. Reads the stored
  /// language every call, so a language switch can never reuse the old one.
  Future<QuoteOutcome> resolveTranslation(QuoteOutcome outcome) async {
    if (outcome is! QuoteShown) return outcome;
    final language = await targetLanguage();
    if (language == TranslationLanguage.sourceLanguage) {
      return outcome.withTranslation(null);
    }
    final resolution = await _translation.resolve(outcome.quote, language);
    return outcome.withTranslation(resolution.translation);
  }

  /// Stored language, defaulting to `id` when unset or invalid.
  Future<TranslationLanguage> targetLanguage() async {
    try {
      return TranslationLanguage.resolve(
        await _credentials.read(quoteTargetLanguageStorageKey),
      );
    } on Object {
      return TranslationLanguage.defaultLanguage;
    }
  }

  Future<QuoteOutcome> _nextOriginal(MoodPreset mood) async {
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
      return QuoteFetched(await _trySave(quote));
    } on QuoteFailure catch (failure) {
      return _fallback(mood, failure);
    } on Object {
      return _fallback(mood, const QuoteFailure(QuoteFailureKind.network));
    }
  }

  Future<String?> _readKey() async {
    try {
      return await _credentials.read(apiNinjasKeyStorageKey);
    } on Object {
      return null;
    }
  }

  /// Persists [quote] and returns it with the canonical stored id, so the
  /// translation attaches to the existing row instead of a throwaway id.
  Future<Quote> _trySave(Quote quote) async {
    try {
      return quote.withId(await _cache.save(quote));
    } on Object {
      return quote;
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
