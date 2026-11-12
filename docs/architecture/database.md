# Database

Two independent SQLite databases, one per client, identical schema. No
migration between platforms; there is no sync. Contract:
[CONTRACTS.md](CONTRACTS.md) §6–§7 and §10.

| | CLI | Mobile |
|---|---|---|
| Engine | `modernc.org/sqlite` (pure Go) | `sqflite` (Android SQLite) |
| Path | `$XDG_DATA_HOME/whatever/whatever.db`, default `~/.local/share/whatever/whatever.db`; `--db` overrides | `<databases dir>/whatever.db` |
| Directory | created `0700` | platform default |
| Schema version | no counter; full DDL runs on every open (`CREATE ... IF NOT EXISTS`) | `version: 2`, `onCreate` + `onUpgrade` |
| PRAGMAs | `journal_mode=WAL`, `busy_timeout=5000`, one open connection | driver defaults |
| Timestamp format | RFC 3339 nano, UTC | ISO 8601 (`toIso8601String()`), UTC |

## DDL

Exactly as created by `apps/cli/internal/cache/sqlite.go` and
`apps/mobile/lib/core/database/app_database.dart`:

```sql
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
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_quotes_content_hash ON quotes(content_hash);
CREATE INDEX IF NOT EXISTS idx_quotes_last_seen_at ON quotes(last_seen_at);

CREATE TABLE IF NOT EXISTS quote_translations (
  id                 TEXT PRIMARY KEY,
  quote_id           TEXT NOT NULL,
  target_language    TEXT NOT NULL,
  translated_content TEXT NOT NULL,
  provider           TEXT NOT NULL,
  translated_at      TEXT NOT NULL,
  updated_at         TEXT NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_translations_quote_language
  ON quote_translations(quote_id, target_language);
```

Column notes:

| Column | Storage |
|---|---|
| `quotes.id` | UUID v4 string. The row identity; survives duplicate saves. Referenced by `quote_translations.quote_id`. |
| `quotes.categories` | Comma-joined, lowercase, deduplicated. Empty string when none. Read by splitting on `,`; empty string → empty list. |
| `quotes.content_hash` | `sha256(normalized content)` hex. Cache identity, not a display field. |
| `quotes.source` | Origin only: `api_ninjas`. `cache` is never written. |
| `quotes.fetched_at` | Set once at insert. |
| `quotes.last_seen_at` | Refreshed on serve and on duplicate save. |
| `quote_translations.target_language` | Azure `to` code from the closed registry, e.g. `id`. |
| `quote_translations.provider` | `azure`. Kept as data, not a schema assumption. |
| `quote_translations.translated_at` | First time this (quote, language) was produced. Never rewritten. |
| `quote_translations.updated_at` | Last content rewrite for the same pair. |

## Index rationale

- `idx_quotes_content_hash` — **UNIQUE**, enforces "one row per quote" and makes
  the CLI's `ON CONFLICT(content_hash)` upsert valid. Without it, dedupe would
  be a race-prone read-then-write.
- `idx_quotes_last_seen_at` — no query currently filters or sorts by it; the
  cache lookup pattern is a filtered `ORDER BY RANDOM()`. It is provisioned for
  future pruning (`DELETE ... WHERE last_seen_at < ?`) and gives a cheap
  ordered scan if one is added. Treat it as unused today, not as load-bearing.
- `idx_translations_quote_language` — **UNIQUE** on `(quote_id, target_language)`.
  Load-bearing twice: it makes the upsert well-defined and it enforces "one
  translation per quote per language" even if a caller races. Every read goes
  through this pair (`WHERE quote_id = ? AND target_language = ?`), so the index
  is the read path, not just a constraint.

There is no index on `quote_translations.quote_id` alone. Every product read is
an exact pair lookup, and the composite index already has `quote_id` as its
leading column.

A category lookup on `quotes` cannot use an index: `categories` is a comma-joined
string matched with `LIKE '%,love,%'`. That is acceptable at personal-cache sizes
(hundreds to low thousands of rows). A join table or FTS index is the upgrade
path if the cache ever grows beyond that.

## Write path: upsert and dedupe

### CLI quotes (`Store.Save`)

```sql
INSERT INTO quotes (id, content, author, work, categories, content_hash, source, fetched_at, last_seen_at)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(content_hash) DO UPDATE SET last_seen_at = excluded.last_seen_at;
```

One statement. On conflict the existing row is untouched except
`last_seen_at`: original `id`, `content`, `author`, `work`, `categories`,
`fetched_at` all survive. `work` is bound as `NULL` when absent.

### Mobile quotes (`SqfliteQuoteCache.save`)

1. `UPDATE quotes SET content=?, author=?, work=?, categories=?, last_seen_at=? WHERE content_hash=?`
2. If `updated > 0`, return.
3. Otherwise `INSERT ... conflictAlgorithm: ignore` with `id`, `content_hash`,
   `source`, `fetched_at`.

On conflict, mobile rewrites `content`, `author`, `work`, and `categories` from
the newer payload while preserving `id`, `source`, and `fetched_at`. The CLI
preserves the original payload. This is a real divergence; it changes only
which casing/wording of an equivalent quote is stored, not the identity rule.

### CLI translations (`Store.SaveTranslation`)

```sql
INSERT INTO quote_translations (id, quote_id, target_language, translated_content, provider, translated_at, updated_at)
VALUES (?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(quote_id, target_language) DO UPDATE SET
  translated_content = excluded.translated_content,
  provider           = excluded.provider,
  updated_at         = excluded.updated_at;
```

### Mobile translations (`SqfliteTranslationCache.save`)

1. `SELECT id FROM quote_translations WHERE quote_id=? AND target_language=? LIMIT 1`
2. Hit → `UPDATE ... SET translated_content=?, provider=?, updated_at=? WHERE id=?`
3. Miss → `INSERT ... conflictAlgorithm: ignore`.

Both platforms therefore have the same observable semantics:

| Field | On conflict |
|---|---|
| `id` | preserved (the new UUID is discarded) |
| `quote_id`, `target_language` | unchanged (they are the conflict key) |
| `translated_content` | overwritten with the fresh text |
| `provider` | overwritten |
| `translated_at` | **preserved** — the first translation time |
| `updated_at` | overwritten |

Timestamps are generated in Go/Dart (`time.Now().UTC()`,
`DateTime.now().toUtc()`), not in SQL. `translated_at` equals `updated_at` on
insert.

## Read path

Mood lookup, mobile — one OR term per category in the pool:

```sql
SELECT * FROM quotes
WHERE (',' || categories || ',') LIKE ?
   OR (',' || categories || ',') LIKE ?
   ...
ORDER BY RANDOM() LIMIT 1;
```

Bindings are `%,<lowercased category>,%`. The wrapping commas let `life` match
`life` inside `love,life,fear` without matching `lifestyle`.

CLI takes zero or more categories and builds the same clause; it calls
`Random(ctx, nil)`, so no `WHERE` is emitted.

Translation lookup, both platforms:

```sql
SELECT id, quote_id, target_language, translated_content, provider, translated_at, updated_at
FROM quote_translations
WHERE quote_id = ? AND target_language = ?;
```

CLI returns `cache.ErrNoTranslation` on no rows; Dart returns `null`. Neither
falls back to another language — a miss is a miss.

Random pick in both: `ORDER BY RANDOM() LIMIT 1`. Fine for a personal cache; it
is a full scan plus sort by a random value. Replace with
`WHERE rowid >= (ABS(RANDOM()) % (SELECT MAX(rowid) FROM quotes))` only if the
table grows into the hundreds of thousands.

Serving a cached row updates `last_seen_at` before returning:
`UPDATE quotes SET last_seen_at = ? WHERE id = ?`. The returned object always
has `source = cache`, regardless of the stored `source`.

## Preservation guarantees

| Event | Guaranteed preserved |
|---|---|
| Re-fetch of the same quote (same `content_hash`) | `quotes.id`, `fetched_at`, and the row count (no duplicate) |
| Translation upsert for an existing pair | `quote_translations.id`, `translated_at` |
| New translation in a second language | All rows for the first language, unchanged |
| v1 → v2 migration (mobile) | Every `quotes` row, `content_hash` index, `last_seen_at` index |
| Opening an existing DB (CLI) | Everything; `CREATE IF NOT EXISTS` is a no-op |

Deletes do not exist in the product, so no cascade or orphan cleanup is needed.
`quote_translations.quote_id` deliberately has no foreign key: cached quotes are
never removed, and a FK would only add write-time failure modes.

## Migration paths

| Platform | Mechanism |
|---|---|
| CLI | No version counter. `Open` runs the full DDL on every start; existing tables are untouched because every statement is `IF NOT EXISTS`. A v1 file (quotes only) gains `quote_translations` and its index on first open. Covered by `TestOpenV1DatabaseAddsTranslationTable`. |
| Mobile | `AppDatabase.schemaVersion = 2`. `onCreate` builds everything; `onUpgrade` runs `_createTranslationsSchema` only when `oldVersion < 2`. Idempotent (`IF NOT EXISTS`), so a partially upgraded DB recovers on next open. Covered by `app_database_migration_test.dart` (v1→v2 keeps quotes; fresh DB has both tables; the unique index rejects a duplicate pair). |

Adding a column later still needs an explicit `onUpgrade` (mobile) and a guarded
`ALTER TABLE` (CLI); editing the base DDL alone will not reach existing
devices or existing files.

## Failure policy

| Situation | CLI | Mobile |
|---|---|---|
| Quote cache write fails | Ignored (`_ = store.Save`); quote still shown | Swallowed in `QuoteService._trySave`; quote still shown |
| Translation write fails | `TranslationErr` set; the fresh translation is not shown that run | Swallowed; fresh translation still shown |
| Quote cache read fails | Treated like an empty cache → `ErrNoQuote`, provider error reported | Caught in `_fallback` → unavailable state with the original failure |
| Translation cache read fails | Reported, no network retry in that run | Ignored, translation still attempted (a broken read must not block it) |
| DB cannot open | stderr `cannot open cache`, exit `1` | Open throws; read/save errors degrade to the same fallback path |
| No matching row | `cache.ErrEmpty` / `cache.ErrNoTranslation` | `null` |
| Cache empty | Explicit "no cached quotes yet", never a synthetic quote | `QuoteUnavailable`, never a synthetic quote |

No transaction wraps fetch + save, and none wraps translation + save; there is
nothing to roll back. Writes are single-row and idempotent on their unique keys.

Related: [domain-model.md](domain-model.md), [api-integration.md](api-integration.md).
