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

The CLI selects a mood per run. On an interactive TTY it shows an inline Bubble Tea
selector (↑/↓ to move, Enter to confirm, Esc/Ctrl+C to exit with code 0). Without a
usable TTY (`whatever | cat`, redirect, `--plain`, `TERM=dumb`) it skips the selector,
uses `guess_what`, and never waits for input. Either way the request rule is unchanged:
one random category from the pool, sent as a single tag.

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

## 8. Configuration and credentials

Both credentials are user-provided. No key is ever committed, bundled, logged, or
echoed back in full.

CLI: env wins over keyring, keyring wins over file.

| Value | Env | Keyring user | File field (`config.toml`, 0600) |
|---|---|---|---|
| API Ninjas key | `WHATEVER_API_KEY` | `api_ninjas` | `api_key` |
| Azure Translator key | `WHATEVER_AZURE_KEY` | `azure_translator` | `azure_key` |
| Azure region | `WHATEVER_AZURE_REGION` | — (not a secret) | `azure_region` |
| Quote translation language | `WHATEVER_TRANSLATION_LANGUAGE` | — (not a secret) | `translation_language` |

Keyring = OS Secret Service (service `whatever`). When the keyring is unavailable
(no session bus, headless, CI), keys fall back to the same 0600 file. Region and
language are not secrets; they always live in the file so they survive without a
session bus. `whatever config show` prints set/unset state and the effective
storage backend, never a value.

Mobile: `flutter_secure_storage` keys `api_ninjas_api_key`, `azure_translator_key`,
`azure_translator_region`, `quote_target_language`. Settings never renders a stored
key; the field stays empty with a `Saved` hint.

## 9. Presentation rules

- Content first. No "ORIGINAL QUOTE / TRANSLATED QUOTE", no language labels,
  no source labels, no category footer on the result view.
- Original is the dominant block (editorial serif on mobile, full width/wrapped
  on CLI). Translation follows as a smaller, muted continuation below a hairline.
- Author appears once, attached to the original.
- Cached state keeps one quiet marker (`offline · cached`). Nothing else.
- Copy and share include both versions when a translation is shown:
  `"content"\n\n— author\n\n translated`. Copy stays predictable: no language tags.
- "Another" keeps the active mood.
- No API call is delayed for animation. Original content renders before the
  translation resolves.
- Translation failure changes nothing about the original quote; no error banner.

CLI specifics:

- Inset layout on a TTY: 2 rows above, 2 rows below, 4 columns left/right.
  Padding shrinks with the terminal (1 column under 40 wide, 2 under 60; 1 row
  under 12 high) and disappears when output is not a TTY so pipes stay clean.
- One shared layout; three theme accents. Body text keeps the terminal's own
  foreground (no background painting, no background-colour probing).
  Accents: `fuck` burgundy/coral, `thank_god` sage, `guess_what` lavender-blue.
  Accent drives the selector highlight, author line, hairline and cached marker.
- Loading copy is the mood's own line from §2, shown with a Bubbles spinner.
  Non-TTY output has no spinner, no ANSI, no padding.
- Moods never change the quote block's structure — only accent and loading copy.

## 10. Translation domain

`source_language` is always `en` (API Ninjas). Translating is additive; original
content is never replaced.

```text
quote_translations
├── id                TEXT PK (UUID v4)
├── quote_id          TEXT NOT NULL  -> quotes.id
├── target_language   TEXT NOT NULL  (Azure code, e.g. `id`)
├── translated_content TEXT NOT NULL
├── provider          TEXT NOT NULL  ('azure')
├── translated_at     TEXT NOT NULL
└── updated_at        TEXT NOT NULL
```

```sql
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

Quote identity is stable: a re-fetched quote dedupes on `content_hash` and keeps
its original `id`, so translations stay attached. No foreign key cascade: cached
quotes are never deleted in the MVP.

### Supported translation languages (Azure `to` codes)

`id` (default), `en`, `ms`, `zh-Hans`, `ja`, `ko`, `hi`, `ar`, `th`, `vi`, `es`,
`pt`, `fr`, `de`, `it`, `nl`, `pl`, `ru`, `tr`, `uk`.

The registry is a closed list: unknown codes are rejected before any request, and
an Azure `400` on the language is surfaced as `unsupportedLanguage`.

## 11. Translation request

```http
POST https://api.cognitive.microsofttranslator.com/translate?api-version=3.0&from=en&to={code}
Ocp-Apim-Subscription-Key: {key}
Ocp-Apim-Subscription-Region: {region}   # omitted when region is empty (global resource)
Content-Type: application/json; charset=UTF-8
```

Body `[{"Text": "<quote content>"}]`. Response `[{"translations":[{"text":"…","to":"id"}]}]`.
Take `[0].translations[0].text`, trim, reject empty.

Timeout 8 s. No retries. One quote per request.

Failure kinds (both platforms): `notConfigured`, `invalidCredentials`,
`unsupportedLanguage`, `rateLimited`, `network`, `invalidPayload`. User-facing
copy stays generic and calm; specifics go to diagnostics only.

`403` counts as `invalidCredentials` (Azure uses it for exhausted trial quota).
`408`, `5xx`, timeouts and transport errors collapse to `network`.

## 12. Translation resolution

1. Original quote resolved first (fresh or cache) and rendered.
2. Look up `(quote_id, target_language)` in `quote_translations`.
3. Hit → present it. No network call.
4. Miss → if credentials present, translate, then upsert on
   `(quote_id, target_language)`; present on success.
5. Failure or missing credentials → original only, no cache write, no retry
   (the UI may retry implicitly on the next quote / next language change).
6. Changing the translation language re-resolves for the new code and never
   displays a translation in a different language.
7. Target language `en` equals the source language: no request, no row, the
   original is the whole answer.

Applies unchanged to cached quotes. `--offline` (CLI) and a dead network
(mobile) still read translations from cache; they never call Azure and never
block the original.

## 13. UI state contract

`Application language: English` is fixed and shown read-only in Settings.
`Quote Translation Language` controls quote content only, default `id`.

Mobile quote screen states: loading → original (translation pending) → translation
revealed with a fade; cached original labelled; translation failure leaves the
original untouched. Settings sections: Application, Quote Preferences,
API Configuration.

