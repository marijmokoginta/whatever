import 'package:sqflite/sqflite.dart';

import '../../../core/database/app_database.dart';
import '../domain/translation.dart';
import 'translation_cache.dart';

/// SQLite-backed translation cache (CONTRACTS §10).
class SqfliteTranslationCache implements TranslationCache {
  SqfliteTranslationCache(this._database);

  final AppDatabase _database;

  static const String table = 'quote_translations';

  @override
  Future<Translation?> get(String quoteId, String targetLanguage) async {
    final db = await _database.open();
    final rows = await db.query(
      table,
      where: 'quote_id = ? AND target_language = ?',
      whereArgs: <Object?>[quoteId, targetLanguage],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _decode(rows.first);
  }

  @override
  Future<void> save(Translation translation) async {
    final db = await _database.open();
    final existing = await db.query(
      table,
      columns: <String>['id'],
      where: 'quote_id = ? AND target_language = ?',
      whereArgs: <Object?>[translation.quoteId, translation.targetLanguage],
      limit: 1,
    );

    final updatedAt = translation.updatedAt.toUtc().toIso8601String();
    if (existing.isNotEmpty) {
      await db.update(
        table,
        <String, Object?>{
          'translated_content': translation.content,
          'provider': translation.provider,
          'updated_at': updatedAt,
        },
        where: 'id = ?',
        whereArgs: <Object?>[existing.first['id']],
      );
      return;
    }

    await db.insert(
      table,
      <String, Object?>{
        'id': translation.id,
        'quote_id': translation.quoteId,
        'target_language': translation.targetLanguage,
        'translated_content': translation.content,
        'provider': translation.provider,
        'translated_at': translation.translatedAt.toUtc().toIso8601String(),
        'updated_at': updatedAt,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  static Translation _decode(Map<String, Object?> row) => Translation(
        id: row['id']! as String,
        quoteId: row['quote_id']! as String,
        targetLanguage: row['target_language']! as String,
        content: row['translated_content']! as String,
        provider: row['provider']! as String,
        translatedAt: DateTime.parse(row['translated_at']! as String).toUtc(),
        updatedAt: DateTime.parse(row['updated_at']! as String).toUtc(),
      );
}
