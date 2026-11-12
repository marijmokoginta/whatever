import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/azure_translator_client.dart';
import '../../../core/network/ninjas_client.dart';
import '../../../core/storage/credential_store.dart';
import '../data/quote_cache.dart';
import '../data/sqflite_quote_cache.dart';
import '../data/sqflite_translation_cache.dart';
import '../data/translation_cache.dart';
import '../domain/translation_language.dart';
import 'quote_service.dart';
import 'translation_service.dart';

final Provider<CredentialStore> credentialStoreProvider =
    Provider<CredentialStore>((ref) => SecureCredentialStore());

final Provider<AppDatabase> appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase();
  ref.onDispose(database.close);
  return database;
});

final Provider<QuoteCache> quoteCacheProvider = Provider<QuoteCache>(
  (ref) => SqfliteQuoteCache(ref.watch(appDatabaseProvider)),
);

final Provider<TranslationCache> translationCacheProvider =
    Provider<TranslationCache>(
  (ref) => SqfliteTranslationCache(ref.watch(appDatabaseProvider)),
);

final Provider<QuoteSourceClient> quoteClientProvider =
    Provider<QuoteSourceClient>((ref) => NinjasClient.create());

final Provider<TranslationClient> translationClientProvider =
    Provider<TranslationClient>((ref) => AzureTranslatorClient.create());

final Provider<TranslationService> translationServiceProvider =
    Provider<TranslationService>(
  (ref) => TranslationService(
    cache: ref.watch(translationCacheProvider),
    client: ref.watch(translationClientProvider),
    credentials: ref.watch(credentialStoreProvider),
  ),
);

final Provider<Random> randomProvider = Provider<Random>((ref) => Random());

final Provider<QuoteService> quoteServiceProvider = Provider<QuoteService>(
  (ref) => QuoteService(
    client: ref.watch(quoteClientProvider),
    cache: ref.watch(quoteCacheProvider),
    credentials: ref.watch(credentialStoreProvider),
    translation: ref.watch(translationServiceProvider),
    random: ref.watch(randomProvider),
  ),
);

/// The active quote translation language. Settings persists it through the
/// credential store; the quote screen listens so a change re-resolves the
/// displayed quote (CONTRACTS §12.6).
class TargetLanguageController extends AsyncNotifier<TranslationLanguage> {
  @override
  Future<TranslationLanguage> build() async {
    try {
      return TranslationLanguage.resolve(
        await ref.read(credentialStoreProvider).read(quoteTargetLanguageStorageKey),
      );
    } on Object {
      return TranslationLanguage.defaultLanguage;
    }
  }

  Future<void> select(TranslationLanguage language) async {
    await ref
        .read(credentialStoreProvider)
        .save(quoteTargetLanguageStorageKey, language.code);
    state = AsyncData(language);
  }
}

final AsyncNotifierProvider<TargetLanguageController, TranslationLanguage>
    targetLanguageProvider =
    AsyncNotifierProvider<TargetLanguageController, TranslationLanguage>(
  TargetLanguageController.new,
);
