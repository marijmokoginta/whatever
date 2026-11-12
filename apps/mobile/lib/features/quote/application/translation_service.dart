import '../../../core/network/azure_translator_client.dart';
import '../../../core/storage/credential_store.dart';
import '../data/translation_cache.dart';
import '../domain/quote.dart';
import '../domain/translation.dart';
import '../domain/translation_language.dart';

/// Translation outcome. `failure` explains a null translation; presentation
/// never shows it (CONTRACTS §12.5).
typedef TranslationResolution = ({
  Translation? translation,
  TranslationFailure? failure,
});

/// Cache → Azure → persist (CONTRACTS §12). Never throws: every failure comes
/// back as a null translation so the original quote is untouched.
class TranslationService {
  TranslationService({
    required TranslationCache cache,
    required TranslationClient client,
    required CredentialStore credentials,
  })  : _cache = cache,
        _client = client,
        _credentials = credentials;

  final TranslationCache _cache;
  final TranslationClient _client;
  final CredentialStore _credentials;

  Future<TranslationResolution> resolve(
    Quote quote,
    TranslationLanguage language,
  ) async {
    if (!TranslationLanguage.isSupported(language.code)) {
      return (
        translation: null,
        failure: const TranslationFailure(
          TranslationFailureKind.unsupportedLanguage,
        ),
      );
    }

    try {
      final cached = await _cache.get(quote.id, language.code);
      if (cached != null) return (translation: cached, failure: null);
    } on Object {
      // A broken cache read must not block translation.
    }

    final key = await _read(azureTranslatorKeyStorageKey);
    if (key == null) {
      return (
        translation: null,
        failure: const TranslationFailure(
          TranslationFailureKind.notConfigured,
        ),
      );
    }
    final region = await _read(azureTranslatorRegionStorageKey) ?? '';

    try {
      final content = await _client.translate(
        apiKey: key,
        region: region,
        text: quote.content,
        targetLanguage: language.code,
      );
      final now = DateTime.now().toUtc();
      final translation = Translation(
        // Same UUID generator as quote ids: stable, local, collision-safe.
        id: newQuoteId(),
        quoteId: quote.id,
        targetLanguage: language.code,
        content: content,
        provider: azureTranslationProvider,
        translatedAt: now,
        updatedAt: now,
      );
      try {
        await _cache.save(translation);
      } on Object {
        // Present the fresh translation even if persisting fails.
      }
      return (translation: translation, failure: null);
    } on TranslationFailure catch (failure) {
      return (translation: null, failure: failure);
    } on Object {
      return (
        translation: null,
        failure: const TranslationFailure(TranslationFailureKind.network),
      );
    }
  }

  Future<String?> _read(String key) async {
    try {
      return await _credentials.read(key);
    } on Object {
      return null;
    }
  }
}
