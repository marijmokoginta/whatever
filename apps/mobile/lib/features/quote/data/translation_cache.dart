import '../domain/translation.dart';

/// Translation cache contract. Identity is `(quoteId, targetLanguage)`
/// (CONTRACTS §10/§12). Upserts keep the original row id.
abstract class TranslationCache {
  Future<Translation?> get(String quoteId, String targetLanguage);

  Future<void> save(Translation translation);
}
