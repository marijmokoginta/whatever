# Domain Model

Source of truth: [CONTRACTS.md](CONTRACTS.md) §1, §2, §3, §5, §6, §10.
Implementations: `apps/cli/internal/domain`, `apps/cli/internal/quote`,
`apps/cli/internal/translation`,
`apps/mobile/lib/features/quote/domain`, `.../mood/domain`.

## Quote

| Field | Type | Semantics |
|---|---|---|
| `id` | string, UUID v4 | Generated locally at fetch (`crypto/rand`, `Random.secure`). Not an API identity. Primary key in the cache, and the key translations attach to. |
| `content` | string | Quote text, trimmed, English. Non-empty by construction: a blank quote is rejected as a payload failure. Never replaced by a translation. |
| `author` | string | Trimmed. `""` when the API omits it; presentation decides the label. Mobile renders `Unknown`; the CLI omits the attribution line. |
| `work` | string? | `null` when the API returns `""` or omits the field. |
| `categories` | string[] | Lowercase, trimmed, deduplicated. Empty array allowed. |
| `source` | enum `api_ninjas` \| `cache` | Provenance at presentation time. Stored rows always carry the true origin (`api_ninjas`); anything read from the cache is presented as `cache`. |
| `fetchedAt` | UTC timestamp | When the provider returned the quote. Never updated after insert. |
| `lastSeenAt` | UTC timestamp | Last time the quote was served or stored. |

Derived values (mobile only, in `quote.dart`):

- `authorLabel`: `author.trim()` or `Unknown`.
- `shareText({translatedContent})`: `"content"`, then `— author` when the author
  is non-empty, then the translation when present and non-blank — joined with
  one blank line between parts. Copy and share use this string only.
  No language tags.

### Timestamp rules

- On a successful fetch: `fetchedAt = lastSeenAt = now`.
- On cache read: `lastSeenAt = now`, `fetchedAt` unchanged
  (`Store.Touch` in Go, `_markSeen` in Dart).
- On a duplicate save: `lastSeenAt` is refreshed; the existing row keeps its
  `id` and `fetchedAt`.

## Translation

One quote rendered into one target language. Additive: it never mutates a
`Quote`. Contract: [CONTRACTS.md](CONTRACTS.md) §10.

| Field | Type | Semantics |
|---|---|---|
| `id` | string, UUID v4 | Row identity. Generated locally (`domain.NewID`, `newQuoteId`). Preserved on upsert. |
| `quoteId` | string | Owning `Quote.id`. Half of the cache key. |
| `targetLanguage` | string | Azure `to` code from the closed registry, e.g. `id`. |
| `content` | string | Translated text, trimmed, non-empty (a blank upstream result is `invalidPayload`). |
| `provider` | string | Always `azure` today. Stored so a future provider can be distinguished without a migration. |
| `translatedAt` | UTC timestamp | When this language was first produced. Kept on upsert. |
| `updatedAt` | UTC timestamp | Last rewrite of `content` for this (quote, language). |

Identity and lifetime:

- `(quoteId, targetLanguage)` is unique. Reading is always an exact pair lookup;
  there is no "any translation for this quote" query in the product.
- Upsert on conflict rewrites `content`, `provider`, `updatedAt` and keeps `id`,
  `translatedAt`.
- No foreign-key cascade. Cached quotes are never deleted in the MVP, so
  translations cannot be orphaned by the product itself.
- `source_language` is always `en`. It is a constant in both clients, not a field.

## Translation language

Closed registry of Azure `to` codes. Default `id`; source `en`. Unknown codes are
rejected before any request. Implementation: `translation.Languages` (Go) and
`enum TranslationLanguage` (Dart).

| Code | Label (mobile) | Code | Label (mobile) |
|---|---|---|---|
| `id` | Indonesian | `es` | Spanish |
| `en` | English | `pt` | Portuguese |
| `ms` | Malay | `fr` | French |
| `zh-Hans` | Chinese (Simplified) | `de` | German |
| `ja` | Japanese | `it` | Italian |
| `ko` | Korean | `nl` | Dutch |
| `hi` | Hindi | `pl` | Polish |
| `ar` | Arabic | `ru` | Russian |
| `th` | Thai | `tr` | Turkish |
| `vi` | Vietnamese | `uk` | Ukrainian |

Resolution rules, identical on both platforms:

| Situation | Result |
|---|---|
| Nothing stored | `id` |
| Stored code in registry | that code |
| Stored code unknown/blank | `id` (silent fallback, no error) |
| Target equals source (`en`) | no translation at all |

## MoodPreset

Shared concept, implemented twice: `MoodPreset` (Dart) and `mood.Mood` (Go).
Ids, labels, descriptions, loading copy and category pools are identical
([CONTRACTS.md](CONTRACTS.md) §2). The mood never leaves the client: the API
still receives a single category tag.

| Field | Type | Notes |
|---|---|---|
| `id` | string | `fuck`, `thank_god`, `guess_what`. Stable; used for palette lookup and routing. |
| `label` | string | Uppercase display label. |
| `description` | string | One line under the label on the home card and in the CLI selector. |
| `loadingCopy` | string | Shown while the first fetch for that mood is in flight. |
| `categories` | string[] | Pool used to pick the single category sent per request. |

`MoodPreset` equality is by `id` only (`operator ==`, `hashCode`), so route
arguments compare predictably. The CLI adds only `mood.Default = guess_what`
(used when there is no usable TTY) and a per-mood accent (`mood.ThemeFor`).
The selector order is fixed: `fuck`, `thank_god`, `guess_what`.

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
- The CLI picks one tag at random from the active mood's pool (the full
  registry for `guess_what`) and sends it as `categories=<tag>`.
- The mood shapes the outgoing request and the presentation only. The cache
  fallback is unfiltered (`Store.Random(ctx, nil)`), so a cached quote may come
  from any pool; mobile additionally tries the mood pool first
  ([api-integration.md](api-integration.md#fallback-order)).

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

Stable quote identity is what keeps translations attached: the deduped row keeps
its original `id`, and translations are keyed by that `id`. See
[database.md](database.md#write-path-upsert-and-dedupe) for the per-platform
upsert details.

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

Translation failures are separate and never reach the user:

| Go `translation.Kind` | Dart `TranslationFailureKind` | Meaning |
|---|---|---|
| `KindNotConfigured` | `notConfigured` | No Azure key. No request is made. |
| `KindInvalidCredentials` | `invalidCredentials` | 401/403 (403 also covers exhausted trial quota). |
| `KindUnsupportedLanguage` | `unsupportedLanguage` | Code outside the registry, or 400 from Azure. |
| `KindRateLimited` | `rateLimited` | 429. |
| `KindNetwork` | `network` | 408, 5xx, timeout, transport error. |
| `KindInvalidPayload` | `invalidPayload` | Unparseable/empty/unexpected response. |

See [api-integration.md](api-integration.md) for the user-facing mapping.
