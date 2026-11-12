# Roadmap

Status of the MVP, then the single next step. Anything not listed as done is
not implemented, regardless of how obvious it looks.

## Next step (do this first)

Live smoke test with real keys on both platforms, now covering translation.
Nothing in the repo has ever called either production endpoint; every test uses
a local server or a fake adapter.

1. Get an API Ninjas key at https://api-ninjas.com/register and an Azure
   Translator key + region from the portal.
2. CLI:
   `cd apps/cli && go build -o whatever . && ./whatever config set-key <KEY> && ./whatever config set-azure-key <AZURE_KEY> && ./whatever config set-azure-region <REGION> && ./whatever`
3. Run it 5–10 times. Expect a different category each time, one quote per run,
   and a translation under the hairline. Confirm the original is always English.
   Use the selector to pick a different mood each run.
4. `./whatever config set-language ja` and re-run twice. The cached quote should
   show Japanese; a newly fetched quote should translate to Japanese.
5. `./whatever --offline` → cached quote plus cached translation, no network.
6. Android: `cd apps/mobile && flutter run`, fill Settings (both keys, region),
   open each mood, press "Another" once per mood, then switch the language with a
   quote on screen and confirm it re-resolves.
7. Force failures: airplane mode (cached translation still shows), then a bad
   Azure key (quote still shows, no banner).
8. Record what was observed: date, platform versions, any upstream field that
   differs from [api-integration.md](../architecture/api-integration.md) or
   [CONTRACTS.md](../architecture/CONTRACTS.md).

If either upstream payload shape differs, fix the contract and both adapters
together — do not patch one client only.

## Done

| Area | State |
|---|---|
| Shared contract for domain, moods, cache, errors | done, `docs/architecture/CONTRACTS.md` |
| Go CLI: fetch, cache, render, spinner, flags, config, exit codes | done |
| Go CLI: inline mood selector (Bubble Tea v2), inset layout, per-mood accents | done |
| Flutter Android app: home, quote, settings, cached badge, copy/share | done |
| 20-category registry and three mood pools | done |
| Normalization + SHA-256 cache identity | done |
| SQLite schema, dedupe, random pick, cache fallback | done |
| Error taxonomy and actionable copy on both clients | done |
| Azure Translator client, 6-kind failure taxonomy, 8 s timeout | done |
| Closed 20-language registry, default `id`, `en` short-circuit | done |
| Two-phase translation on both clients (original first, translation additive) | done |
| `quote_translations` table, `(quote_id, language)` upsert, v1→v2 migration | done |
| Credentials: keyring + 0600 fallback (CLI), secure storage keys (mobile) | done |
| Settings: three sections, language sheet, Azure key + region | done |
| Content-first result: original dominant, hairline + muted italic translation | done |
| Copy/share include both versions | done |
| Reduced motion, semantics labels, AA-targeted palettes | done |
| Unit + widget + cache/migration tests, device smoke test scaffold | done |
| This documentation set | done |

Evidence for each row is linked from
[product-spec.md](../product/product-spec.md#definition-of-done).

## Candidate next work (not started)

Each item needs a decision before code; none is implied by the MVP.

| Candidate | Trigger |
|---|---|
| Live-key smoke test, both upstreams | Before calling translation done. See above. |
| On-device DB upgrade test (real v1 install → v2) | Before shipping an update over an existing install. Unit tests cover the migration with `sqflite_common_ffi`, not a device file. |
| Release signing config | Before any distribution. `build.gradle.kts` currently signs release with debug keys. |
| Device test run on a low-end Android phone | Before calling the UI done on hardware, not just widget tests. |
| CI: `go test`, `flutter analyze`, `flutter test` | First shared contribution or first regression. |
| Remember the last CLI mood | Option only, not started. Would need a stored preference and a way to reset it; today every run starts on `fuck`. |
| `--mood <id>` flag for scripts | Option only, not started. Non-TTY runs are fixed to `guess_what`; a flag would let cron/aliases choose a pool without a pty. Needs validation against the three ids and a decision on flag-vs-selector precedence. |
| Layout for the selector hint under ~35 columns | Option only. The hint clips today; labels and descriptions do not. Shorten the hint or drop it when width is too small. |
| Migrate the quote block from lipgloss v1 to v2 | Option only. Both majors coexist today (v2 is indirect via bubbles); a single styling library is tidier, not required. |
| Search/filter in the language picker | Only if the registry grows well past 20 entries; a 20-row sheet does not need it. |
| Translate-on-demand for a specific quote | Product decision; today translation follows the global language setting. |
| Retry or backoff for translation | If real-world 429s become common; today a failure just means "no translation". |
| explicit `--offline` equivalent in the app | If users ask for a forced-offline mode; today it is fallback-only. |
| Second translation provider | Would be the first real reason for a provider abstraction (D10). |
| History or favorites | Product decision, not a technical gap. Changes the "one quote, leave" premise. |
| iOS target | Requires an Apple toolchain and a separate key-storage review. |

## Out of scope

Excluded by the MVP definition, not deferred:

- Accounts, auth, sync, or any backend.
- Multiple quotes per request, pagination, premium API parameters
  (`limit`, `offset`, `safe`, `quoteauthors`).
- Retries, background refresh, translation prefetch, scheduled notifications.
- Translating UI copy; editing or correcting stored translations.
- Auto language detection or OS-locale-driven language selection.
- A general interactive TUI beyond the one-shot mood selector: no full-screen
  mode, history, or navigation.
- Feed, search, category browser, social sharing beyond the system share sheet.

Related: [setup.md](setup.md), [../product/product-spec.md](../product/product-spec.md).
