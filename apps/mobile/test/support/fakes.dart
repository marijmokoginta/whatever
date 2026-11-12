import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:whatever/core/network/azure_translator_client.dart';
import 'package:whatever/core/storage/credential_store.dart';
import 'package:whatever/features/quote/data/quote_cache.dart';
import 'package:whatever/features/quote/data/translation_cache.dart';
import 'package:whatever/features/quote/domain/quote.dart';
import 'package:whatever/features/quote/domain/translation.dart';

class InMemoryCredentialStore implements CredentialStore {
  InMemoryCredentialStore({
    String? apiKey,
    String? azureKey,
    String? azureRegion,
    String? language,
  }) : values = <String, String>{
          apiNinjasKeyStorageKey: ?apiKey,
          azureTranslatorKeyStorageKey: ?azureKey,
          azureTranslatorRegionStorageKey: ?azureRegion,
          quoteTargetLanguageStorageKey: ?language,
        };

  final Map<String, String> values;
  int reads = 0;

  @override
  Future<void> clear(String key) async => values.remove(key);

  @override
  Future<String?> read(String key) async {
    reads++;
    final value = values[key]?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  @override
  Future<void> save(String key, String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      values.remove(key);
    } else {
      values[key] = trimmed;
    }
  }
}

/// Cache fake that mimics the contract: pool match first, then any quote.
class InMemoryQuoteCache implements QuoteCache {
  InMemoryQuoteCache([List<Quote>? initial])
      : quotes = <Quote>[...?initial];

  final List<Quote> quotes;
  int reads = 0;

  @override
  Future<Quote?> randomAny() async {
    reads++;
    return quotes.isEmpty ? null : quotes.first;
  }

  @override
  Future<Quote?> randomForCategories(Set<String> categories) async {
    reads++;
    for (final quote in quotes) {
      if (quote.categories.any(categories.contains)) {
        return quote.asCached();
      }
    }
    return null;
  }

  @override
  Future<String> save(Quote quote) async {
    for (final existing in quotes) {
      if (existing.content.trim().toLowerCase() ==
          quote.content.trim().toLowerCase()) {
        return existing.id;
      }
    }
    quotes.add(quote);
    return quote.id;
  }
}

class InMemoryTranslationCache implements TranslationCache {
  final Map<String, Translation> rows = <String, Translation>{};
  int saves = 0;

  static String _key(String quoteId, String language) =>
      '$quoteId|$language';

  @override
  Future<Translation?> get(String quoteId, String targetLanguage) async =>
      rows[_key(quoteId, targetLanguage)];

  @override
  Future<void> save(Translation translation) async {
    saves++;
    final key = _key(translation.quoteId, translation.targetLanguage);
    final existing = rows[key];
    rows[key] = existing == null
        ? translation
        : existing.copyWith(
            content: translation.content,
            provider: translation.provider,
            updatedAt: translation.updatedAt,
          );
  }
}

class FakeTranslationClient implements TranslationClient {
  FakeTranslationClient({this.result, this.failure, this.delay});

  String? result;
  TranslationFailure? failure;
  Duration? delay;
  int calls = 0;
  String? lastKey;
  String? lastRegion;
  String? lastText;
  String? lastLanguage;

  @override
  Future<String> translate({
    required String apiKey,
    required String region,
    required String text,
    required String targetLanguage,
  }) async {
    calls++;
    lastKey = apiKey;
    lastRegion = region;
    lastText = text;
    lastLanguage = targetLanguage;
    final wait = delay;
    if (wait != null) await Future<void>.delayed(wait);
    final error = failure;
    if (error != null) throw error;
    return result ?? 'translated';
  }
}

Quote testQuote({
  String id = 'quote-id',
  String content = 'The only way out is through.',
  String author = 'Robert Frost',
  String? work,
  List<String> categories = const <String>['wisdom'],
  QuoteSource source = QuoteSource.api,
}) {
  final now = DateTime.utc(2026, 11, 11, 12);
  return Quote(
    id: id,
    content: content,
    author: author,
    work: work,
    categories: categories,
    source: source,
    fetchedAt: now,
    lastSeenAt: now,
  );
}

Translation testTranslation({
  String id = 'translation-id',
  String quoteId = 'quote-id',
  String targetLanguage = 'id',
  String content = 'Satu-satunya jalan keluar adalah melewatinya.',
  String provider = azureTranslationProvider,
}) {
  final now = DateTime.utc(2026, 11, 11, 12, 5);
  return Translation(
    id: id,
    quoteId: quoteId,
    targetLanguage: targetLanguage,
    content: content,
    provider: provider,
    translatedAt: now,
    updatedAt: now,
  );
}

/// Dio adapter fake. Records the outgoing request so tests can prove the API
/// key never leaves the header.
class CapturingHttpAdapter implements HttpClientAdapter {
  CapturingHttpAdapter(this.handler);

  final FutureOr<ResponseBody> Function(RequestOptions options) handler;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(Object? payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    payload is String ? payload : jsonEncode(payload),
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}
