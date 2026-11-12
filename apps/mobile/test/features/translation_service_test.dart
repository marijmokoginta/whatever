import 'package:flutter_test/flutter_test.dart';
import 'package:whatever/features/quote/application/translation_service.dart';
import 'package:whatever/features/quote/domain/translation.dart';
import 'package:whatever/features/quote/domain/translation_language.dart';

import '../support/fakes.dart';

void main() {
  late InMemoryTranslationCache translations;
  late FakeTranslationClient client;
  late InMemoryCredentialStore credentials;
  late TranslationService service;

  setUp(() {
    translations = InMemoryTranslationCache();
    client = FakeTranslationClient(result: 'Halo dunia.');
    credentials = InMemoryCredentialStore(azureKey: 'azure-key');
    service = TranslationService(
      cache: translations,
      client: client,
      credentials: credentials,
    );
  });

  test('cache hit never calls the client', () async {
    await translations.save(
      testTranslation(quoteId: 'q1', content: 'Dari cache'),
    );

    final result = await service.resolve(
      testQuote(id: 'q1'),
      TranslationLanguage.indonesian,
    );

    expect(result.translation?.content, 'Dari cache');
    expect(result.failure, isNull);
    expect(client.calls, 0);
  });

  test('cache miss translates and persists', () async {
    final result = await service.resolve(
      testQuote(id: 'q1', content: 'Hello world.'),
      TranslationLanguage.indonesian,
    );

    expect(result.translation?.content, 'Halo dunia.');
    expect(result.translation?.quoteId, 'q1');
    expect(result.translation?.targetLanguage, 'id');
    expect(result.translation?.provider, azureTranslationProvider);
    expect(client.calls, 1);
    expect(client.lastText, 'Hello world.');
    expect(client.lastLanguage, 'id');
    expect(client.lastKey, 'azure-key');
    expect(client.lastRegion, '');
    expect(translations.rows, hasLength(1));
    expect(translations.saves, 1);
  });

  test('client failure returns null with a reason and writes nothing',
      () async {
    client.failure = const TranslationFailure(
      TranslationFailureKind.rateLimited,
    );

    final result = await service.resolve(
      testQuote(),
      TranslationLanguage.indonesian,
    );

    expect(result.translation, isNull);
    expect(result.failure?.kind, TranslationFailureKind.rateLimited);
    expect(translations.rows, isEmpty);
    expect(translations.saves, 0);
  });

  test('missing Azure key returns null without a network call', () async {
    credentials = InMemoryCredentialStore();
    service = TranslationService(
      cache: translations,
      client: client,
      credentials: credentials,
    );

    final result = await service.resolve(
      testQuote(),
      TranslationLanguage.indonesian,
    );

    expect(result.translation, isNull);
    expect(result.failure?.kind, TranslationFailureKind.notConfigured);
    expect(client.calls, 0);
  });

  test('language switch uses the requested language and caches per language',
      () async {
    final quote = testQuote(id: 'q1');

    client.result = '日本語';
    final japanese = await service.resolve(quote, TranslationLanguage.japanese);
    client.result = 'Deutsch';
    final german = await service.resolve(quote, TranslationLanguage.german);

    expect(japanese.translation?.targetLanguage, 'ja');
    expect(german.translation?.targetLanguage, 'de');
    expect(client.lastLanguage, 'de');
    expect(translations.rows.keys, containsAll(<String>['q1|ja', 'q1|de']));

    final again = await service.resolve(quote, TranslationLanguage.japanese);
    expect(again.translation?.content, '日本語');
    expect(client.calls, 2);
  });

  test('region is forwarded from storage', () async {
    credentials = InMemoryCredentialStore(
      azureKey: 'azure-key',
      azureRegion: 'southeastasia',
    );
    service = TranslationService(
      cache: translations,
      client: client,
      credentials: credentials,
    );

    await service.resolve(testQuote(), TranslationLanguage.indonesian);

    expect(client.lastRegion, 'southeastasia');
  });
}
