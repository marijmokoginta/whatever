# Database

Two independent SQLite databases, one per client, identical schema. No
migration between platforms; there is no sync. Contract:
[CONTRACTS.md](CONTRACTS.md) §6–§7.

| | CLI | Mobile |
|---|---|---|
| Engine | `modernc.org/sqlite` (pure Go) | `sqflite` (Android SQLite) |
| Path | `$XDG_DATA_HOME/whatever/whatever.db`, default `~/.local/share/whatever/whatever.db`; `--db` overrides | `<databases dir>/whatever.db` |
| Directory | created `0700` | platform default |
| Schema version | created if missing, no versioning | `version: 1`, `onCreate` only |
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
```

Column notes:

| Column | Storage |
|---|---|
| `id` | UUID v4 string. The row identity; survives duplicate saves. |
| `categories` | Comma-joined, lowercase, deduplicated. Empty string when none. Read by splitting on `,`; empty string → empty list. |
| `content_hash` | `sha256(normalized content)` hex. Cache identity, not a display field. |
| `source` | Origin only: `api_ninjas`. `cache` is never written. |
| `fetched_at` | Set once at insert. |
| `last_seen_at` | Refreshed on serve and on duplicate save. |

## Index rationale

- `idx_quotes_content_hash` — **UNIQUE**, enforces "one row per quote" and makes
  the CLI's `ON CONFLICT(content_hash)` upsert valid. Without it, dedupe would
  be a race-prone read-then-write.
- `idx_quotes_last_seen_at` — no query currently filters or sorts by it; the
  cache lookup pattern is a filtered `ORDER BY RANDOM()`. It is provisioned for
  future pruning (`DELETE ... WHERE last_seen_at < ?`) and gives a cheap
  ordered scan if one is added. Treat it as unused today, not as load-bearing.

A category lookup cannot use an index: `categories` is a comma-joined string
matched with `LIKE '%,love,%'`. That is acceptable at personal-cache sizes
(hundreds to low thousands of rows). A join table or FTS index is the upgrade
path if the cache ever grows beyond that.

## Write path: upsert and dedupe

### CLI (`Store.Save`)

```sql
INSERT INTO quotes (id, content, author, work, categories, content_hash, source, fetched_at, last_seen_at)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
ON CONFLICT(content_hash) DO UPDATE SET last_seen_at = excluded.last_seen_at;
```

One statement. On conflict the existing row is untouched except
`last_seen_at`: original `id`, `content`, `author`, `work`, `categories`,
`fetched_at` all survive. `work` is bound as `NULL` when absent.

### Mobile (`SqfliteQuoteCache.save`)

1. `UPDATE quotes SET content=?, author=?, work=?, categories=?, last_seen_at=? WHERE content_hash=?`
2. If `updated > 0`, return.
3. Otherwise `INSERT ... conflictAlgorithm: ignore` with `id`, `content_hash`,
   `source`, `fetched_at`.

On conflict, mobile rewrites `content`, `author`, `work`, and `categories` from
the newer payload while preserving `id`, `source`, and `fetched_at`. The CLI
preserves the original payload. This is a real divergence; it changes only
which casing/wording of an equivalent quote is stored, not the identity rule.

Timestamps are generated in the adapter (`time.Now().UTC()`,
`DateTime.now().toUtc()`), not in SQL.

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

Random pick in both: `ORDER BY RANDOM() LIMIT 1`. Fine for a personal cache; it
is a full scan plus sort by a random value. Replace with
`WHERE rowid >= (ABS(RANDOM()) % (SELECT MAX(rowid) FROM quotes))` only if the
table grows into the hundreds of thousands.

Serving a cached row updates `last_seen_at` before returning:
`UPDATE quotes SET last_seen_at = ? WHERE id = ?`. The returned object always
has `source = cache`, regardless of the stored `source`.

## Failure policy

| Situation | CLI | Mobile |
|---|---|---|
| Cache write fails | Ignored (`_ = store.Save`); quote still shown | Swallowed in `QuoteService._trySave`; quote still shown |
| Cache read fails | Treated like an empty cache → `ErrNoQuote`, provider error reported | Caught in `_fallback` → unavailable state with the original failure |
| DB cannot open | stderr `cannot open cache`, exit `1` | Open throws; read/save errors degrade to the same fallback path |
| No matching row | `cache.ErrEmpty` | `null` |
| Cache empty | Explicit "no cached quotes yet", never a synthetic quote | `QuoteUnavailable`, never a synthetic quote |

No transaction wraps fetch + save; there is nothing to roll back. Writes are
single-row and idempotent on `content_hash`.

## Schema changes

There are no migrations. The mobile DB opens at `version: 1` with only
`onCreate`; the CLI runs `CREATE ... IF NOT EXISTS` on every open. Any future
column change needs an explicit `onUpgrade` (mobile) and a guarded
`ALTER TABLE` (CLI) — adding a column to the DDL alone will not reach existing
devices.

Related: [domain-model.md](domain-model.md), [api-integration.md](api-integration.md).
