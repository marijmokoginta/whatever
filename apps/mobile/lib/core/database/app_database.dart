import 'package:sqflite/sqflite.dart';

/// Owns the on-device SQLite connection. Schema is fixed by CONTRACTS §7.
class AppDatabase {
  AppDatabase({DatabaseFactory? factory, String? path})
      : _factory = factory,
        _path = path;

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
      options: OpenDatabaseOptions(version: 1, onCreate: _createSchema),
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
  }
}
