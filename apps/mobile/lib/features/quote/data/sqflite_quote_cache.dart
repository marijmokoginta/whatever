import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../domain/quote.dart';
import '../domain/quote_identity.dart';
import 'quote_cache.dart';

/// SQLite-backed cache. Query shape follows CONTRACTS §6; cached quotes are
/// reconstructed as [QuoteSource.cache] so the UI can label them.
class SqfliteQuoteCache implements QuoteCache {
  SqfliteQuoteCache(this._database);

  final AppDatabase _database;

  @override
  Future<String> save(Quote quote) async {
    final db = await _database.open();
    final now = DateTime.now().toUtc().toIso8601String();
    final hash = quoteContentHash(quote.content);
    final values = <String, Object?>{
      'content': quote.content,
      'author': quote.author,
      'work': quote.work,
      'categories': _encodeCategories(quote.categories),
      'last_seen_at': now,
    };

    final updated = await db.update(
      'quotes',
      values,
      where: 'content_hash = ?',
      whereArgs: <Object?>[hash],
    );
    if (updated == 0) {
      await db.insert(
        'quotes',
        <String, Object?>{
          'id': quote.id,
          ...values,
          'content_hash': hash,
          'source': quote.source.value,
          'fetched_at': quote.fetchedAt.toUtc().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    // Read back the stored id: on a hash conflict the row keeps its original
    // id, so the freshly generated one is already stale.
    final rows = await db.query(
      'quotes',
      columns: <String>['id'],
      where: 'content_hash = ?',
      whereArgs: <Object?>[hash],
      limit: 1,
    );
    return rows.isEmpty ? quote.id : rows.first['id']! as String;
  }

  @override
  Future<Quote?> randomForCategories(Set<String> categories) async {
    final normalized = categories
        .map((category) => category.trim().toLowerCase())
        .where((category) => category.isNotEmpty)
        .toSet();
    if (normalized.isEmpty) return randomAny();

    final db = await _database.open();
    final clause = List<String>.filled(
      normalized.length,
      "(',' || categories || ',') LIKE ?",
    ).join(' OR ');
    final rows = await db.query(
      'quotes',
      where: clause,
      whereArgs: normalized.map((category) => '%,$category,%').toList(),
      orderBy: 'RANDOM()',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _markSeen(db, rows.first);
  }

  @override
  Future<Quote?> randomAny() async {
    final db = await _database.open();
    final rows = await db.query(
      'quotes',
      orderBy: 'RANDOM()',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _markSeen(db, rows.first);
  }

  Future<Quote> _markSeen(Database db, Map<String, Object?> row) async {
    final seenAt = DateTime.now().toUtc();
    await db.update(
      'quotes',
      <String, Object?>{'last_seen_at': seenAt.toIso8601String()},
      where: 'id = ?',
      whereArgs: <Object?>[row['id']],
    );

    final rawCategories = row['categories'] as String? ?? '';
    return Quote(
      id: row['id']! as String,
      content: row['content']! as String,
      author: row['author'] as String? ?? '',
      work: row['work'] as String?,
      categories: rawCategories.isEmpty
          ? const <String>[]
          : List<String>.unmodifiable(rawCategories.split(',')),
      source: QuoteSource.cache,
      fetchedAt: DateTime.parse(row['fetched_at']! as String).toUtc(),
      lastSeenAt: seenAt,
    );
  }

  static String _encodeCategories(List<String> categories) {
    final seen = <String>{};
    for (final category in categories) {
      final normalized = category.trim().toLowerCase();
      if (normalized.isNotEmpty) seen.add(normalized);
    }
    return seen.join(',');
  }
}
