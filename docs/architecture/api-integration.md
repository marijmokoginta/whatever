# API Integration

Upstream: API Ninjas random quotes. Both clients call it directly; there is no
proxy. Contract: [CONTRACTS.md](CONTRACTS.md) §3–§4.

## Request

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

Never sent — premium-only on API Ninjas, and unused here:

| Param | Why not |
|---|---|
| `limit` | Default result count is 1, which is all the product uses. |
| `offset` | No pagination. |
| `safe` | No content filtering tier. |
| `quoteauthors` | No author lookup feature. |

Sending two categories would also be wrong: `categories` is AND-combined, so
`?categories=love,fear` requires both tags on one quote and usually returns an
empty array.

## Response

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

## Error taxonomy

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
A cached quote always exits `0`, even when the provider failed; the provider
message goes to stderr.

Mobile status mapping in `_mapError`: only 400 and 403 become `invalidKey`; 404,
5xx, and Dio transport/timeout errors become `network`. Everything else falls
through to `network`.

## Fallback order

| Platform | Order on provider failure |
|---|---|
| Mobile | random cached quote matching the active mood pool → random cached quote from any pool → unavailable screen |
| CLI | random cached quote from any row (no category filter) → `no cached quotes yet` |

Both mark the served row `source = cache`, refresh `last_seen_at`, and show an
explicit marker: `SOURCE: CACHE` in the CLI footer, `OFFLINE · CACHED` badge on
mobile. A cache write failure is ignored; the fetched quote is still returned.

No request is delayed for animation, and a spinner never blocks the fetch:
mobile starts the request in `initState`, the CLI starts the spinner *before*
`service.Next` and stops it immediately after.

## Security constraints

- Key is read from env/TOML (CLI) or Keystore (mobile) at call time.
- Response bodies are never echoed to the user; upstream error text could carry
  the key back. CLI errors are fixed strings.
- Tests enforce this: `ninjas_test.go` (error text never contains the secret),
  `ninjas_client_test.dart` (key only in the header, query contains only
  `categories`).

See [database.md](database.md) for what is stored locally.
