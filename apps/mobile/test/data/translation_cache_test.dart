import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:whatever/core/database/app_database.dart';
import 'package:whatever/features/quote/data/sqflite_quote_cache.dart';
import 'package:whatever/features/quote/data/sqflite_translation_cache.dart';
import 'package:whatever/features/quote/domain/translation.dart';

import '../support/fakes.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory tempDir;
  late AppDatabase database;
  late SqfliteTranslationCache cache;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('whatever_translation');
    database = AppDatabase(
      factory: databaseFactoryFfi,
      path: '${tempDir.path}/whatever.db',
    );
    cache = SqfliteTranslationCache(database);
  });

  tearDown(() async {
    await database.close();
    await tempDir.delete(recursive: true);
  });

  test('miss returns null', () async {
    expect(await cache.get('quote-id', 'id'), isNull);
  });

  test('hit returns the stored translation', () async {
    final translation = testTranslation();
    await cache.save(translation);

    final stored = await cache.get(translation.quoteId, translation.targetLanguage);

    expect(stored, isNotNull);
    expect(stored!.id, translation.id);
    expect(stored.content, translation.content);
    expect(stored.provider, azureTranslationProvider);
    expect(stored.translatedAt, translation.translatedAt);
  });

  test('duplicate upsert keeps the original id and refreshes content', () async {
    final first = testTranslation(id: 'original-id', content: 'pertama');
    await cache.save(first);

    final second = Translation(
      id: 'second-id',
      quoteId: first.quoteId,
      targetLanguage: first.targetLanguage,
      content: 'kedua',
      provider: 'azure',
      translatedAt: DateTime.utc(2026, 11, 12),
      updatedAt: DateTime.utc(2026, 11, 12),
    );
    await cache.save(second);

    final stored = await cache.get(first.quoteId, first.targetLanguage);
    expect(stored!.id, 'original-id');
    expect(stored.content, 'kedua');
    expect(stored.translatedAt, first.translatedAt);
    expect(stored.updatedAt, second.updatedAt);

    final db = await database.open();
    final rows = await db.query('quote_translations');
    expect(rows, hasLength(1));
  });

  test('one quote keeps a translation per language', () async {
    await cache.save(testTranslation(id: 'id-row', content: 'Halo'));
    await cache.save(
      testTranslation(id: 'ja-row', targetLanguage: 'ja', content: 'こんにちは'),
    );

    expect((await cache.get('quote-id', 'id'))!.content, 'Halo');
    expect((await cache.get('quote-id', 'ja'))!.content, 'こんにちは');
    expect(await cache.get('quote-id', 'de'), isNull);
  });

  test('the original quote row is untouched', () async {
    final quotes = SqfliteQuoteCache(database);
    await quotes.save(testQuote(id: 'q1', content: 'Original text'));

    await cache.save(testTranslation(quoteId: 'q1', content: 'Teks asli'));

    final db = await database.open();
    final rows = await db.query('quotes');
    expect(rows, hasLength(1));
    expect(rows.single['content'], 'Original text');
  });
}
