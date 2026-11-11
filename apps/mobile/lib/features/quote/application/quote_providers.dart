import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/network/ninjas_client.dart';
import '../../../core/storage/api_key_store.dart';
import '../data/quote_cache.dart';
import '../data/sqflite_quote_cache.dart';
import 'quote_service.dart';

final Provider<ApiKeyStore> apiKeyStoreProvider =
    Provider<ApiKeyStore>((ref) => SecureApiKeyStore());

final Provider<AppDatabase> appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase();
  ref.onDispose(database.close);
  return database;
});

final Provider<QuoteCache> quoteCacheProvider = Provider<QuoteCache>(
  (ref) => SqfliteQuoteCache(ref.watch(appDatabaseProvider)),
);

final Provider<QuoteSourceClient> quoteClientProvider =
    Provider<QuoteSourceClient>((ref) => NinjasClient.create());

final Provider<Random> randomProvider = Provider<Random>((ref) => Random());

final Provider<QuoteService> quoteServiceProvider = Provider<QuoteService>(
  (ref) => QuoteService(
    client: ref.watch(quoteClientProvider),
    cache: ref.watch(quoteCacheProvider),
    keyStore: ref.watch(apiKeyStoreProvider),
    random: ref.watch(randomProvider),
  ),
);
