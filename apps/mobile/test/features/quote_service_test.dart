import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:whatever/core/network/ninjas_client.dart';
import 'package:whatever/features/mood/domain/mood_preset.dart';
import 'package:whatever/features/quote/application/quote_outcome.dart';
import 'package:whatever/features/quote/application/quote_service.dart';
import 'package:whatever/features/quote/domain/quote.dart';
import 'package:whatever/features/quote/domain/quote_failure.dart';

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
  required InMemoryKeyStore keyStore,
}) =>
    QuoteService(
      client: client,
      cache: cache,
      keyStore: keyStore,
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
        keyStore: InMemoryKeyStore(),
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
      final cached = testQuote(categories: <String>['love'], source: QuoteSource.cache);
      final service = buildService(
        client: _FakeClient(quote: testQuote()),
        cache: InMemoryQuoteCache(<Quote>[cached]),
        keyStore: InMemoryKeyStore(),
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
      keyStore: InMemoryKeyStore('api-key'),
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
        client: _FakeClient(failure: const QuoteFailure(QuoteFailureKind.network)),
        cache: InMemoryQuoteCache(<Quote>[cached]),
        keyStore: InMemoryKeyStore('api-key'),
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
        client: _FakeClient(failure: const QuoteFailure(QuoteFailureKind.rateLimited)),
        cache: InMemoryQuoteCache(<Quote>[cached]),
        keyStore: InMemoryKeyStore('api-key'),
      );

      final outcome = await service.next(MoodPreset.fuck);

      expect(outcome, isA<QuoteFromCache>());
      expect((outcome as QuoteFromCache).quote.content, 'Cached humor');
    });

    test('empty cache reports the original failure kind', () async {
      final service = buildService(
        client: _FakeClient(failure: const QuoteFailure(QuoteFailureKind.rateLimited)),
        cache: InMemoryQuoteCache(),
        keyStore: InMemoryKeyStore('api-key'),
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
        keyStore: InMemoryKeyStore('api-key'),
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
      keyStore: InMemoryKeyStore('api-key'),
    );

    await service.next(MoodPreset.thankGod);

    expect(MoodPreset.thankGod.categories, contains(client.lastCategory));
  });
}
