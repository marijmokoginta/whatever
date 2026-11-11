# Whatever. — Shared Behavior Contracts

Single source of truth for behavior that must be identical in `apps/cli` (Go) and
`apps/mobile` (Flutter). Code is not shared between platforms; these contracts are.

## 1. Domain model — Quote

| Field | Type | Notes |
|---|---|---|
| `id` | string (UUID v4) | Generated locally on fetch. Not the API identity. |
| `content` | string | Quote text, trimmed. Never empty. |
| `author` | string | Empty string when API omits it. Presentation decides the placeholder. |
| `work` | string? | `null` when API returns `""` or omits it. |
| `categories` | string[] | Normalized lowercase tags from the provider. May be empty. |
| `source` | enum | `api_ninjas` \| `cache`. |
| `fetchedAt` | timestamp (UTC) | When the provider returned it. |
| `lastSeenAt` | timestamp (UTC) | Last time this quote was served or stored. |

A cached quote presented to the user sets `source = cache`. Cached quotes are never
labelled as freshly fetched.

## 2. Mood presets

Mood is a product concept; the API knows only categories.

| Mood id | Label | Loading copy | Categories |
|---|---|---|---|
| `fuck` | FUCK | Finding the words you might need... | love, relationships, life, fear, truth, wisdom, philosophy |
| `thank_god` | THANK GOD | A little reminder of the good things... | faith, happiness, inspirational, success, courage, nature |
| `guess_what` | GUESS WHAT | Let's see what life has for you... | all 20 supported categories |

`guess_what` uses the full registry, not a curated subset.

The CLI has no mood selection (MVP). It draws one category at random from `all`
categories and sends that single tag, same request rule as every mood.

## 3. Category registry (verified against API Ninjas, 2026-11)

`wisdom, philosophy, life, truth, inspirational, relationships, love, faith, humor,
success, courage, happiness, art, writing, fear, nature, time, freedom, death,
leadership`

Constraints verified in docs:

- `categories` is AND semantics → send **exactly one** category per request.
- `limit` / `offset` / `safe` / `quoteauthors` are premium-only → do not use them.
- Default result count is 1, which is all we need.
- Endpoint: `GET https://api.api-ninjas.com/v2/randomquotes`.
- Response is a JSON **array** of `{quote, author, work, categories[]}`.

## 4. Request rule

1. Pick one category at random from the mood pool.
2. `GET /v2/randomquotes?categories={category}` with header `X-Api-Key`.
3. Timeout 10 s (CLI 8 s), no retries in MVP.
4. Take element `[0]` of the array; reject empty arrays.
5. Reject a blank `quote`.

Error taxonomy (both platforms):

| Condition | User-facing behavior |
|---|---|
| HTTP 400 with `error` about key/quota | actionable message, then cache fallback |
| HTTP 429 | "rate limited, try again later", then cache fallback |
| HTTP 5xx / timeout / network | "can't reach the quote service", then cache fallback |
| Empty/invalid payload | treated as provider failure |
| No key configured | actionable message **without** a network call; cache fallback |

Cache fallback is attempted for every provider failure. No-key is a configuration
error, not a network error, but still allows reading the cache.

## 5. Normalization and cache identity

`content_hash = sha256(normalized_content)` hex.

`normalized_content`: trim → collapse internal whitespace runs to one space →
lowercase → strip one leading and one trailing `"` or `“”`.

Cache is keyed by `content_hash` (`UNIQUE`). Re-fetching the same quote refreshes
`last_seen_at` instead of inserting a duplicate.

## 6. Cache query

- Mood lookup: `categories` stored as a comma-joined, lowercase, deduplicated list
  wrapped by commas on read (`',' || categories || ',' LIKE '%,{cat},%'`).
- Random pick among matches: `ORDER BY RANDOM() LIMIT 1`.
- If the mood pool yields nothing: fall back to any cached quote.
- If the cache is empty: explicit empty-cache state (see §4), never a fake quote.
- CLI uses the same query with no category filter.

## 7. SQLite schema (per platform, independent DB)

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

`source` in the table records where the row came from originally (`api_ninjas`).
`source = cache` is a presentation-time value.

## 8. Configuration

CLI: `WHATEVER_API_KEY` env wins; else `$XDG_CONFIG_HOME/whatever/config.toml`
(default `~/.config/whatever/config.toml`, mode `0600`). `whatever config set-key`
writes that file. DB: `$XDG_DATA_HOME/whatever/whatever.db`
(default `~/.local/share/whatever/whatever.db`).

Mobile: API key in `flutter_secure_storage` under key `api_ninjas_api_key`, edited
from Settings. No key in source, build config, or logs. Never log the key.

## 9. Presentation rules

- Cached quote shows an explicit `OFFLINE` / cached marker.
- Copy/share act on quote text + author only.
- "Another" keeps the active mood.
- No API call is delayed for animation.
