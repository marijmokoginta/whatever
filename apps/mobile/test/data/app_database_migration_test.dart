import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:whatever/core/database/app_database.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory tempDir;
  late String path;
  late AppDatabase database;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('whatever_migration');
    path = '${tempDir.path}/whatever.db';
    database = AppDatabase(factory: databaseFactoryFfi, path: path);
  });

  tearDown(() async {
    await database.close();
    await tempDir.delete(recursive: true);
  });

  Future<void> createV1Database() async {
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS quotes (
              id           TEXT PRIMARY KEY,
              content      TEXT NOT NULL,
              author       TEXT NOT NULL DEFAULT '',
              work         TEXT,
              categories   TEXT NOT NULL DEFAULT '',
              content_hash TEXT NOT NULL,
              source       TEXT NOT NULL,
              fetched_at   TEXT NOT NULL,
              last_seen_at TEXT NOT NULL
            )
          ''');
          await db.execute(
            'CREATE UNIQUE INDEX IF NOT EXISTS idx_quotes_content_hash '
            'ON quotes(content_hash)',
          );
          await db.execute(
            'CREATE INDEX IF NOT EXISTS idx_quotes_last_seen_at '
            'ON quotes(last_seen_at)',
          );
        },
      ),
    );
    await db.insert('quotes', <String, Object?>{
      'id': 'kept-id',
      'content': 'Survives the migration.',
      'author': 'Someone',
      'work': null,
      'categories': 'wisdom',
      'content_hash': 'hash-1',
      'source': 'api_ninjas',
      'fetched_at': '2026-11-01T00:00:00.000Z',
      'last_seen_at': '2026-11-01T00:00:00.000Z',
    });
    await db.close();
  }

  test('v1 database upgrades to v2 and keeps existing quotes', () async {
    await createV1Database();

    final db = await database.open();

    expect(await db.getVersion(), AppDatabase.schemaVersion);
    final quotes = await db.query('quotes');
    expect(quotes, hasLength(1));
    expect(quotes.single['id'], 'kept-id');
    expect(quotes.single['content'], 'Survives the migration.');

    await db.insert('quote_translations', <String, Object?>{
      'id': 'translation-id',
      'quote_id': 'kept-id',
      'target_language': 'id',
      'translated_content': 'Bertahan dari migrasi.',
      'provider': 'azure',
      'translated_at': '2026-11-02T00:00:00.000Z',
      'updated_at': '2026-11-02T00:00:00.000Z',
    });
    final translations = await db.query('quote_translations');
    expect(translations, hasLength(1));

    final indexes = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'index' "
      "AND name = 'idx_translations_quote_language'",
    );
    expect(indexes, hasLength(1));
  });

  test('fresh database creates both tables', () async {
    final db = await database.open();

    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name IN ('quotes', 'quote_translations')",
    );
    expect(tables.map((row) => row['name']), containsAll(<String>[
      'quotes',
      'quote_translations',
    ]));
  });

  test('translation unique index rejects a duplicate quote/language', () async {
    final db = await database.open();
    final row = <String, Object?>{
      'quote_id': 'q1',
      'target_language': 'id',
      'translated_content': 'Satu',
      'provider': 'azure',
      'translated_at': '2026-11-02T00:00:00.000Z',
      'updated_at': '2026-11-02T00:00:00.000Z',
    };

    await db.insert('quote_translations', <String, Object?>{
      ...row,
      'id': 'a',
    });

    expect(
      () => db.insert('quote_translations', <String, Object?>{
        ...row,
        'id': 'b',
      }),
      throwsA(isA<DatabaseException>()),
    );
  });
}
