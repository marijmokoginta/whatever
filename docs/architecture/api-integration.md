# API Integration

Two upstreams, called directly from each client; no proxy.

| Upstream | Purpose | Contract |
|---|---|---|
| API Ninjas | Random quote source (`en`) | [CONTRACTS.md](CONTRACTS.md) §3–§5 |
| Azure Translator | Quote translation | [CONTRACTS.md](CONTRACTS.md) §11 |

## API Ninjas — request

```
GET https://api.api-ninjas.com/v2/randomquotes
X-Api-Key: <key>
Accept: application/json
```

| Part | Value | Notes |
|---|---|---|
| Method / path | `GET /v2/randomquotes` | Mobile stores the base URL `https://api.api-ninjas.com` and the path separately. |
| Auth | `X-Api-Key` header | Key never appears in the URL, body, or logs. |
| Query params | `categories=<one tag>` | Both platforms always send exactly one tag, drawn from the active pool (CLI: full registry). |
| `User-Agent` | `whatever-cli/0.1.0` | CLI only; version comes from `cmd.Version`. |
| Timeout | 10 s mobile, 8 s CLI | CLI default of `--timeout`; mobile sets connect/receive/send to 10 s. |
| Retries | none | MVP. |
| Body | none | No POST body is sent. |

Never sent — premium-only on API Ninjas, and unused here. Adding translation did
not change this list:

| Param | Why not |
|---|---|
| `limit` | Default result count is 1, which is all the product uses. |
| `offset` | No pagination. |
| `safe` | No content filtering tier. |
| `quoteauthors` | No author lookup feature. |

Sending two categories would also be wrong: `categories` is AND-combined, so
`?categories=love,fear` requires both tags on one quote and usually returns an
empty array.

## API Ninjas — response

A JSON **array**, even for a single result:

```json
[
  {
    "quote": "The only way out is through.",
    "author": "Robert Frost",
    "work": "",
    "categories": ["wisdom", "life"]
  }
]
```

Decoding rules:

1. Payload must be an array; take element `[0]`.
2. Empty array, non-object element, missing/blank `quote` → payload failure.
3. `author` and `work` are trimmed. Empty `work` → `null`. Missing `author` → `""`.
4. `categories` tags are trimmed, lowercased, deduplicated.
5. CLI caps the response read at 1 MiB; anything beyond is not parsed.
6. A UUID v4 and `fetchedAt`/`lastSeenAt` are assigned locally.

## Azure Translator — request

One quote per request. Source is always `en`.

```
POST https://api.cognitive.microsofttranslator.com/translate?api-version=3.0&from=en&to=id
Ocp-Apim-Subscription-Key: <key>
Ocp-Apim-Subscription-Region: <region>
Content-Type: application/json; charset=UTF-8

[{"Text":"The only way out is through."}]
```

| Part | Value | Notes |
|---|---|---|
| Method / path | `POST /translate` | `endpoint` constant in `internal/translation/azure.go`; `endpoint` + base URL in `azure_translator_client.dart`. |
| Query | `api-version=3.0`, `from=en`, `to=<code>` | `from` and `to` are query params, not headers. |
| Auth header | `Ocp-Apim-Subscription-Key` | The only place the key travels. Never in the URL, body, or a log. |
| Region header | `Ocp-Apim-Subscription-Region` | **Omitted entirely** when the region is empty (global resource). Trimmed before use. |
| Content type | `application/json; charset=UTF-8` | Sent on both platforms. |
| Body | `[{"Text":"<quote content>"}]` | Single-element array. Text is trimmed first; a blank text is rejected locally as `invalidPayload`. |
| Timeout | 8 s | Mobile sets connect/receive/send to 8 s. CLI uses the run's `--timeout` (default 8 s) as the context deadline. |
| Retries | none | A failure is a missing translation, not a queue item. |
| Response size cap | 1 MiB (CLI) | Larger bodies are rejected as `invalidPayload` before parsing. |

Local pre-checks, before any request, on both platforms:

1. Blank key → `notConfigured`.
2. Code outside the closed registry → `unsupportedLanguage`.
3. Target `en` → the caller never calls the client at all (see
   [CONTRACTS.md](CONTRACTS.md) §12.7).

## Azure Translator — response

```json
[
  {
    "translations": [
      { "text": "Satu-satunya jalan keluar adalah menembusnya.", "to": "id" }
    ]
  }
]
```

Decoding rules:

1. Payload must be an array with at least one element.
2. `[0].translations` must be a non-empty array.
3. Take `[0].translations[0].text`, trim it, reject blank.
4. Anything else → `invalidPayload`.

The `to` field in the response is not verified against the requested code; the
requested code is what gets stored.

## Azure — status mapping

| Condition | CLI `translation.Kind` | Mobile `TranslationFailureKind` | Then |
|---|---|---|---|
| No key (local check) | `KindNotConfigured` | `notConfigured` | No request; original only |
| Unknown code (local check) | `KindUnsupportedLanguage` | `unsupportedLanguage` | No request; original only |
| 400 | `KindUnsupportedLanguage` | `unsupportedLanguage` | Original only |
| 401, 403 | `KindInvalidCredentials` | `invalidCredentials` | Original only. 403 also means exhausted trial quota. |
| 429 | `KindRateLimited` | `rateLimited` | Original only |
| 408, 5xx, unexpected status | `KindNetwork` | `network` | Original only |
| Timeout / transport error | `KindNetwork` | `network` | Original only |
| Unparseable / empty payload, oversize body | `KindInvalidPayload` | `invalidPayload` | Original only |

Nothing in this table produces user-facing copy. The result view simply has no
translation; `TranslationErr` / the failure record is diagnostic only. Error
strings are static and never include the key or the upstream body
(`azure_test.go` asserts the key never appears).

## Quote — error taxonomy (unchanged)

| Condition | CLI detection | Mobile detection | User-facing copy | Then |
|---|---|---|---|---|
| 400 or 403 | `KindAuth` | `invalidKey` | CLI: `API key missing, invalid, or quota exceeded (run 'whatever config set-key <KEY>' or set WHATEVER_API_KEY)`. Mobile: "That key didn't work." + "Check the key in Settings." + Open Settings button. | Cache fallback |
| 429 | `KindRateLimited` | `rateLimited` | CLI: `rate limited by API Ninjas, try again later`. Mobile: "Easy there." + "give it a minute". | Cache fallback |
| 5xx, 404, transport error | `KindUnreachable` | `network` | CLI: `can't reach the quote service`. Mobile: "Can't reach the quotes." | Cache fallback |
| Timeout | `KindUnreachable` | `network` | Same as above. | Cache fallback |
| Empty / invalid payload | `KindPayload` | `invalidPayload` | CLI: `the quote service returned an unusable response`. Mobile: "That didn't parse." | Cache fallback |
| No key configured | `cfg.APIKey == ""`; no request is made | `_readKey() == null`; no request is made | CLI: `no API key. Run 'whatever config set-key <KEY>' or set WHATEVER_API_KEY.` Mobile: "No key, no quotes." + Open Settings. | Cache fallback |
| Provider failed, cache empty | `ErrNoQuote` | `QuoteUnavailable` | CLI: `no cached quotes yet.` plus the provider message. Mobile: keeps the failure-specific screen. | Explicit empty state, never a fake quote |

Exit codes (CLI): `0` success (fresh or cached), `1` provider failure with empty
cache, `2` configuration error (no key or unreadable config) with empty cache.
Quitting the mood selector with Esc/Ctrl+C is also `0`: it is a deliberate exit,
not a failure. A cached quote always exits `0`, even when the provider failed.

Mobile status mapping in `_mapError`: only 400 and 403 become `invalidKey`; 404,
5xx, and Dio transport/timeout errors become `network`.

A translation failure never changes the exit code and never adds a stderr line.

## Fallback order

| Platform | Order on provider failure |
|---|---|
| Mobile | random cached quote matching the active mood pool → random cached quote from any pool → unavailable screen |
| CLI | random cached quote from any row (no category filter) → `no cached quotes yet` |

Both mark the served row `source = cache`, refresh `last_seen_at`, and show a
single quiet marker: `offline · cached` (CLI renderer and mobile `CachedBadge`
use the same string; ASCII terminals render `offline - cached`). A cache write
failure is ignored; the fetched quote is still returned.

Translation follows the same principle: a cache-read failure or a network
failure degrades to "no translation", never to an error state or an exit-code
change.

## Security constraints

- Keys are read from env/keyring/TOML (CLI) or Keystore (mobile) at call time.
- Response bodies are never echoed to the user; upstream error text could carry
  the key back. CLI errors are fixed strings.
- Tests enforce this: `ninjas_test.go`, `azure_test.go` (error text never
  contains the secret), `ninjas_client_test.dart` (key only in the header),
  `azure_translator_client_test.dart` (timeout maps to `network` without leaking
  the key).

See [database.md](database.md) for what is stored locally.
