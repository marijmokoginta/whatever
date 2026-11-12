import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:whatever/core/network/ninjas_client.dart';
import 'package:whatever/core/storage/credential_store.dart';
import 'package:whatever/features/mood/domain/mood_preset.dart';
import 'package:whatever/features/quote/application/quote_outcome.dart';
import 'package:whatever/features/quote/application/quote_service.dart';
import 'package:whatever/features/quote/application/translation_service.dart';
import 'package:whatever/features/quote/domain/quote.dart';
import 'package:whatever/features/quote/domain/quote_failure.dart';
import 'package:whatever/features/quote/domain/translation.dart';

import '../support/fakes.dart';

class _FakeClient implements QuoteSourceClient {
  _FakeClient({this.quote, this.failure});

  Quote? quote;
  Object? failure;
  int calls = 0;
  String? lastCategory;

  @override
  Future<Quote> fetch({
    required String apiKey,
    required String category,
  }) async {
    calls++;
    lastCategory = category;
    final error = failure;
    if (error != null) throw error;
    return quote!;
  }
}

QuoteService buildService({
  required QuoteSourceClient client,
  required InMemoryQuoteCache cache,
  required InMemoryCredentialStore credentials,
  InMemoryTranslationCache? translations,
  FakeTranslationClient? translator,
}) =>
    QuoteService(
      client: client,
      cache: cache,
      credentials: credentials,
      translation: TranslationService(
        cache: translations ?? InMemoryTranslationCache(),
        client: translator ?? FakeTranslationClient(),
        credentials: credentials,
      ),
      random: Random(7),
    );

void main() {
  group('no API key', () {
    test('does not touch the network and reports missingKey', () async {
      final client = _FakeClient(quote: testQuote());
      final cache = InMemoryQuoteCache();
      final service = buildService(
        client: client,
        cache: cache,
        credentials: InMemoryCredentialStore(),
      );

      final outcome = await service.next(MoodPreset.fuck);

      expect(client.calls, 0);
      expect(cache.reads, greaterThan(0));
      expect(outcome, isA<QuoteUnavailable>());
      expect(
        (outcome as QuoteUnavailable).failure.kind,
        QuoteFailureKind.missingKey,
      );
    });

    test('still serves the cache when a key is missing', () async {
      final cached = testQuote(
        categories: <String>['love'],
        source: QuoteSource.cache,
      );
      final service = buildService(
        client: _FakeClient(quote: testQuote()),
        cache: InMemoryQuoteCache(<Quote>[cached]),
        credentials: InMemoryCredentialStore(),
      );

      final outcome = await service.next(MoodPreset.fuck);

      expect(outcome, isA<QuoteFromCache>());
      expect((outcome as QuoteFromCache).quote.content, cached.content);
      expect(outcome.quote.source, QuoteSource.cache);
    });
  });

  test('successful fetch is persisted and returned as fresh', () async {
    final fetched = testQuote(content: 'Fresh one', categories: <String>['life']);
    final cache = InMemoryQuoteCache();
    final service = buildService(
      client: _FakeClient(quote: fetched),
      cache: cache,
      credentials: InMemoryCredentialStore(apiKey: 'api-key'),
    );

    final outcome = await service.next(MoodPreset.fuck);

    expect(outcome, isA<QuoteFetched>());
    final quote = (outcome as QuoteFetched).quote;
    expect(quote.content, 'Fresh one');
    expect(quote.source, QuoteSource.api);
    expect(cache.quotes, hasLength(1));
    expect(cache.quotes.single.content, 'Fresh one');
  });

  group('provider failure falls back to the cache', () {
    test('mood-pool match wins and is labelled cached', () async {
      final cached = testQuote(
        content: 'Cached love',
        categories: <String>['love'],
        source: QuoteSource.api,
      );
      final service = buildService(
        client: _FakeClient(
          failure: const QuoteFailure(QuoteFailureKind.network),
        ),
        cache: InMemoryQuoteCache(<Quote>[cached]),
        credentials: InMemoryCredentialStore(apiKey: 'api-key'),
      );

      final outcome = await service.next(MoodPreset.fuck);

      expect(outcome, isA<QuoteFromCache>());
      final quote = (outcome as QuoteFromCache).quote;
      expect(quote.content, 'Cached love');
      expect(quote.source, QuoteSource.cache);
    });

    test('falls back to any cached quote when the pool has no match', () async {
      final cached = testQuote(
        content: 'Cached humor',
        categories: <String>['humor'],
      );
      final service = buildService(
        client: _FakeClient(
          failure: const QuoteFailure(QuoteFailureKind.rateLimited),
        ),
        cache: InMemoryQuoteCache(<Quote>[cached]),
        credentials: InMemoryCredentialStore(apiKey: 'api-key'),
      );

      final outcome = await service.next(MoodPreset.fuck);

      expect(outcome, isA<QuoteFromCache>());
      expect((outcome as QuoteFromCache).quote.content, 'Cached humor');
    });

    test('empty cache reports the original failure kind', () async {
      final service = buildService(
        client: _FakeClient(
          failure: const QuoteFailure(QuoteFailureKind.rateLimited),
        ),
        cache: InMemoryQuoteCache(),
        credentials: InMemoryCredentialStore(apiKey: 'api-key'),
      );

      final outcome = await service.next(MoodPreset.thankGod);

      expect(outcome, isA<QuoteUnavailable>());
      expect(
        (outcome as QuoteUnavailable).failure.kind,
        QuoteFailureKind.rateLimited,
      );
    });

    test('invalid payloads are treated as provider failures', () async {
      final service = buildService(
        client: _FakeClient(
          failure: const QuoteFailure(QuoteFailureKind.invalidPayload),
        ),
        cache: InMemoryQuoteCache(),
        credentials: InMemoryCredentialStore(apiKey: 'api-key'),
      );

      final outcome = await service.next(MoodPreset.guessWhat);

      expect(outcome, isA<QuoteUnavailable>());
      expect(
        (outcome as QuoteUnavailable).failure.kind,
        QuoteFailureKind.invalidPayload,
      );
    });
  });

  test('picks a category from the active mood pool', () async {
    final client = _FakeClient(quote: testQuote());
    final service = buildService(
      client: client,
      cache: InMemoryQuoteCache(),
      credentials: InMemoryCredentialStore(apiKey: 'api-key'),
    );

    await service.next(MoodPreset.thankGod);

    expect(MoodPreset.thankGod.categories, contains(client.lastCategory));
  });

  group('two-phase translation', () {
    test('original is emitted before the translation resolves', () async {
      final translator = FakeTranslationClient(
        result: 'Terjemahan.',
        delay: const Duration(milliseconds: 30),
      );
      final service = buildService(
        client: _FakeClient(quote: testQuote()),
        cache: InMemoryQuoteCache(),
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'azure-key',
          language: 'id',
        ),
        translator: translator,
      );

      final original = await service.next(MoodPreset.fuck);

      expect(original, isA<QuoteFetched>());
      expect((original as QuoteFetched).translation, isNull);
      expect(original.translationPending, isTrue);
      expect(translator.calls, 0);

      final resolved = await service.resolveTranslation(original);

      expect(resolved, isA<QuoteFetched>());
      final shown = resolved as QuoteFetched;
      expect(shown.translation?.content, 'Terjemahan.');
      expect(shown.translationPending, isFalse);
      expect(translator.calls, 1);
    });

    test('translation failure still yields the original quote', () async {
      final translator = FakeTranslationClient(
        failure: const TranslationFailure(
          TranslationFailureKind.invalidCredentials,
        ),
      );
      final service = buildService(
        client: _FakeClient(quote: testQuote(content: 'Keep me')),
        cache: InMemoryQuoteCache(),
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'bad-key',
        ),
        translator: translator,
      );

      final original = await service.next(MoodPreset.fuck);
      final resolved = await service.resolveTranslation(original);

      expect(resolved, isA<QuoteFetched>());
      expect((resolved as QuoteFetched).quote.content, 'Keep me');
      expect(resolved.translation, isNull);
      expect(resolved.translationPending, isFalse);
    });

    test('missing Azure credentials skip the network entirely', () async {
      final translator = FakeTranslationClient(result: 'Nope');
      final service = buildService(
        client: _FakeClient(quote: testQuote()),
        cache: InMemoryQuoteCache(),
        credentials: InMemoryCredentialStore(apiKey: 'api-key'),
        translator: translator,
      );

      final original = await service.next(MoodPreset.fuck);
      final resolved = await service.resolveTranslation(original);

      expect(resolved, isA<QuoteFetched>());
      expect((resolved as QuoteFetched).translation, isNull);
      expect(translator.calls, 0);
    });

    test('cached quote resolves its stored translation without a client call',
        () async {
      final cached = testQuote(
        id: 'cached-id',
        content: 'Cached quote',
        categories: <String>['love'],
        source: QuoteSource.cache,
      );
      final translations = InMemoryTranslationCache()
        ..rows['cached-id|id'] = testTranslation(
          quoteId: 'cached-id',
          content: 'Kutipan tersimpan.',
        );
      final translator = FakeTranslationClient(result: 'Unused');
      final service = buildService(
        client: _FakeClient(
          failure: const QuoteFailure(QuoteFailureKind.network),
        ),
        cache: InMemoryQuoteCache(<Quote>[cached]),
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'azure-key',
        ),
        translations: translations,
        translator: translator,
      );

      final outcome = await service.next(MoodPreset.fuck);
      final resolved = await service.resolveTranslation(outcome);

      expect(resolved, isA<QuoteFromCache>());
      final shown = resolved as QuoteFromCache;
      expect(shown.quote.source, QuoteSource.cache);
      expect(shown.translation?.content, 'Kutipan tersimpan.');
      expect(translator.calls, 0);
    });

    test('language switch resolves with the stored language', () async {
      final translator = FakeTranslationClient(result: '翻訳');
      final credentials = InMemoryCredentialStore(
        apiKey: 'api-key',
        azureKey: 'azure-key',
        language: 'ja',
      );
      final service = buildService(
        client: _FakeClient(quote: testQuote()),
        cache: InMemoryQuoteCache(),
        credentials: credentials,
        translator: translator,
      );

      final first = await service.next(MoodPreset.fuck);
      await service.resolveTranslation(first);
      expect(translator.lastLanguage, 'ja');

      await credentials.save(quoteTargetLanguageStorageKey, 'de');
      final resolved = await service.resolveTranslation(first);

      expect(translator.lastLanguage, 'de');
      expect((resolved as QuoteShown).translation?.targetLanguage, 'de');
    });

    test('English target skips translation (source language)', () async {
      final translator = FakeTranslationClient(result: 'Same');
      final service = buildService(
        client: _FakeClient(quote: testQuote(content: 'English already')),
        cache: InMemoryQuoteCache(),
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'azure-key',
          language: 'en',
        ),
        translator: translator,
      );

      final outcome = await service.next(MoodPreset.fuck);
      final shown = outcome as QuoteShown;

      expect(shown.translationPending, isFalse);

      final resolved = await service.resolveTranslation(outcome);

      expect((resolved as QuoteShown).translation, isNull);
      expect(translator.calls, 0);
    });

    test('re-fetched quote reuses its stored id and translation', () async {
      final cache = InMemoryQuoteCache();
      final translations = InMemoryTranslationCache();
      final translator = FakeTranslationClient(result: 'Terjemahan.');
      final client = _FakeClient(
        quote: testQuote(id: 'first-id', content: 'Same words.'),
      );
      final service = buildService(
        client: client,
        cache: cache,
        credentials: InMemoryCredentialStore(
          apiKey: 'api-key',
          azureKey: 'azure-key',
        ),
        translations: translations,
        translator: translator,
      );

      final first = await service.next(MoodPreset.fuck) as QuoteShown;
      await service.resolveTranslation(first);

      client.quote = testQuote(id: 'second-id', content: 'Same words.');
      final second = await service.next(MoodPreset.fuck) as QuoteShown;
      final resolved = await service.resolveTranslation(second) as QuoteShown;

      expect(second.quote.id, first.quote.id);
      expect(resolved.translation?.content, 'Terjemahan.');
      expect(translator.calls, 1);
      expect(translations.rows, hasLength(1));
    });
  });
}
