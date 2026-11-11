# Domain Model

Source of truth: [CONTRACTS.md](CONTRACTS.md) §1, §2, §3, §5, §6. Implementations:
`apps/cli/internal/domain`, `apps/cli/internal/quote`,
`apps/mobile/lib/features/quote/domain`, `.../mood/domain`.

## Quote

| Field | Type | Semantics |
|---|---|---|
| `id` | string, UUID v4 | Generated locally at fetch (`crypto/rand`, `Random.secure`). Not an API identity. Primary key in the cache. |
| `content` | string | Quote text, trimmed. Non-empty by construction: a blank quote is rejected as a payload failure. |
| `author` | string | Trimmed. `""` when the API omits it; presentation decides the label. Mobile renders `Unknown`; the CLI omits the attribution line. |
| `work` | string? | `null` when the API returns `""` or omits the field. |
| `categories` | string[] | Lowercase, trimmed, deduplicated. Empty array allowed. |
| `source` | enum `api_ninjas` \| `cache` | Provenance at presentation time. Stored rows always carry the true origin (`api_ninjas`); anything read from the cache is presented as `cache`. |
| `fetchedAt` | UTC timestamp | When the provider returned the quote. Never updated after insert. |
| `lastSeenAt` | UTC timestamp | Last time the quote was served or stored. |

Derived values (mobile only, in `quote.dart`):

- `authorLabel`: `author.trim()` or `Unknown`.
- `shareText`: `"content"` when the author is empty, otherwise
  `"content" — author`. Copy and share use this string only.

### Timestamp rules

- On a successful fetch: `fetchedAt = lastSeenAt = now`.
- On cache read: `lastSeenAt = now`, `fetchedAt` unchanged
  (`Store.Touch` in Go, `_markSeen` in Dart).
- On a duplicate save: `lastSeenAt` is refreshed; the existing row keeps its
  `id` and `fetchedAt`.

## MoodPreset

Mobile-only type. The CLI has no moods.

| Field | Type | Notes |
|---|---|---|
| `id` | string | `fuck`, `thank_god`, `guess_what`. Stable; used for palette lookup and analytics-free routing. |
| `label` | string | Uppercase display label. |
| `description` | string | One line under the label on the home card. |
| `loadingCopy` | string | Shown while the first fetch for that mood is in flight. |
| `categories` | string[] | Pool used to pick the single category sent per request. |

`MoodPreset` equality is by `id` only (`operator ==`, `hashCode`), so route
arguments compare predictably.

| id | label | description | loadingCopy |
|---|---|---|---|
| `fuck` | FUCK | Life's being difficult. | Finding the words you might need... |
| `thank_god` | THANK GOD | Something feels right. | A little reminder of the good things... |
| `guess_what` | GUESS WHAT | Surprise me. | Let's see what life has for you... |

## Category registry

Verified against API Ninjas docs, 2026-11. Exactly these 20, lowercase:

`wisdom, philosophy, life, truth, inspirational, relationships, love, faith,
humor, success, courage, happiness, art, writing, fear, nature, time, freedom,
death, leadership`

Pool membership:

| Category | `fuck` | `thank_god` | `guess_what` |
|---|:--:|:--:|:--:|
| love | x | | x |
| relationships | x | | x |
| life | x | | x |
| fear | x | | x |
| truth | x | | x |
| wisdom | x | | x |
| philosophy | x | | x |
| faith | | x | x |
| happiness | | x | x |
| inspirational | | x | x |
| success | | x | x |
| courage | | x | x |
| nature | | x | x |
| humor | | | x |
| art | | | x |
| writing | | | x |
| time | | | x |
| freedom | | | x |
| death | | | x |
| leadership | | | x |

Rules that follow from the registry:

- `categories` uses AND semantics upstream, so a request carries **one** tag
  picked at random from the active pool.
- `guess_what` reuses the full registry; it is not a curated subset.
- The CLI picks one tag at random from the full registry and sends it as
  `categories=<tag>`.

## Normalization and cache identity

```
normalized := trim → collapse internal whitespace runs to one space → lowercase
              → strip one leading quote char → strip one trailing quote char
content_hash := sha256(normalized), lowercase hex
```

Stripped characters: `"`, `“`, `”`.

Implementation detail, cross-platform:

| Platform | Function | Edge behavior |
|---|---|---|
| Go | `domain.NormalizedContent` | Strips leading `"` or `“`; trailing `"` or `”`. |
| Dart | `normalizeQuoteContent` | Strips any of `"`, `“`, `”` from either edge. |

Both agree on ordinary input (`"Hello"`, `“Hello”`, mixed case, repeated
spaces, tabs, newlines). They can disagree only on mismatched glyphs such as a
quote starting with `”`; that input is not produced by the provider in normal
operation.

`content_hash` is the cache identity: `UNIQUE` index, dedupe on re-fetch, and
the reason re-fetching a quote updates `last_seen_at` instead of duplicating the
row. The full-word rule keeps `"Hello  World"` and `"hello world"` identical.

## Failure types

Not domain objects, but they shape presentation:

| Go | Dart | Meaning |
|---|---|---|
| `provider.KindAuth` | `QuoteFailureKind.invalidKey` | 400/403: missing, invalid key, or quota exhausted. |
| `provider.KindRateLimited` | `rateLimited` | 429. |
| `provider.KindUnreachable` | `network` | 5xx, 404, timeout, transport error. |
| `provider.KindPayload` | `invalidPayload` | Non-array JSON, empty array, blank quote. |
| — | `missingKey` | No key configured; mobile only, no network call. |
| `service.ErrNoQuote` | `QuoteUnavailable` | Provider failed and cache is empty. |

See [api-integration.md](api-integration.md) for the user-facing mapping.
