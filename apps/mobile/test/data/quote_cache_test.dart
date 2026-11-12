import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:whatever/core/database/app_database.dart';
import 'package:whatever/features/quote/data/sqflite_quote_cache.dart';
import 'package:whatever/features/quote/domain/quote.dart';

import '../support/fakes.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory tempDir;
  late AppDatabase database;
  late SqfliteQuoteCache cache;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('whatever_cache_test');
    database = AppDatabase(
      factory: databaseFactoryFfi,
      path: '${tempDir.path}/whatever.db',
    );
    cache = SqfliteQuoteCache(database);
  });

  tearDown(() async {
    await database.close();
    await tempDir.delete(recursive: true);
  });

  test('dedupes by content_hash and refreshes instead of inserting', () async {
    final firstId = await cache.save(
      testQuote(
        id: 'first',
        content: 'Hello  World',
        categories: <String>['love', 'life'],
      ),
    );
    final secondId = await cache.save(
      testQuote(
        id: 'second',
        content: 'hello world',
        categories: <String>['life'],
      ),
    );

    final db = await database.open();
    final rows = await db.query('quotes');
    expect(rows, hasLength(1));
    expect(rows.single['content'], 'hello world');
    expect(rows.single['last_seen_at'], isNotNull);
    // The stored row keeps its original id; both saves report it so
    // translations attach to the live row (CONTRACTS §10).
    expect(firstId, 'first');
    expect(secondId, 'first');
  });

  test('mood lookup matches the comma-wrapped category list', () async {
    await cache.save(
      testQuote(
        id: 'a',
        content: 'Love quote',
        categories: <String>['relationships', 'love'],
      ),
    );
    await cache.save(
      testQuote(id: 'b', content: 'Humor quote', categories: <String>['humor']),
    );

    final hit = await cache.randomForCategories(<String>{'love'});
    final miss = await cache.randomForCategories(<String>{'faith'});

    expect(hit, isNotNull);
    expect(hit!.content, 'Love quote');
    expect(hit.source, QuoteSource.cache);
    expect(miss, isNull);
  });

  test('randomAny returns something when the pool misses', () async {
    await cache.save(
      testQuote(content: 'Only quote', categories: <String>['humor']),
    );

    final quote = await cache.randomAny();

    expect(quote, isNotNull);
    expect(quote!.content, 'Only quote');
    expect(quote.source, QuoteSource.cache);
  });

  test('empty cache returns null instead of a fake quote', () async {
    expect(await cache.randomForCategories(<String>{'love'}), isNull);
    expect(await cache.randomAny(), isNull);
  });
}
