import 'package:sqflite/sqflite.dart';

/// Owns the on-device SQLite connection. Schema is fixed by CONTRACTS §7 and
/// §10 (`quote_translations` since schema version 2).
class AppDatabase {
  AppDatabase({DatabaseFactory? factory, String? path})
      : _factory = factory,
        _path = path;

  static const int schemaVersion = 2;

  final DatabaseFactory? _factory;
  final String? _path;

  Database? _database;
  Future<Database>? _opening;

  Future<Database> open() {
    final existing = _database;
    if (existing != null) return Future<Database>.value(existing);
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final path = _path ?? '${await factory.getDatabasesPath()}/whatever.db';
    final database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: _createSchema,
        onUpgrade: _upgradeSchema,
      ),
    );
    _database = database;
    return database;
  }

  Future<void> close() async {
    final database = _database;
    _database = null;
    _opening = null;
    await database?.close();
  }

  static Future<void> _createSchema(Database db, int version) async {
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
    await _createTranslationsSchema(db);
  }

  /// v1 databases keep their quotes; the translation table and its unique
  /// index are additive (CONTRACTS §10).
  static Future<void> _upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await _createTranslationsSchema(db);
    }
  }

  static Future<void> _createTranslationsSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS quote_translations (
        id                 TEXT PRIMARY KEY,
        quote_id           TEXT NOT NULL,
        target_language    TEXT NOT NULL,
        translated_content TEXT NOT NULL,
        provider           TEXT NOT NULL,
        translated_at      TEXT NOT NULL,
        updated_at         TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_translations_quote_language '
      'ON quote_translations(quote_id, target_language)',
    );
  }
}
