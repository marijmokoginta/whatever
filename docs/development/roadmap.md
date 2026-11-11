# Roadmap

Status of the MVP, then the single next step. Anything not listed as done is
not implemented, regardless of how obvious it looks.

## Next step (do this first)

Live API smoke test with a real key on both platforms. Nothing in the repo has
ever called the production endpoint; every test uses a local server or a fake
adapter.

1. Get a key at https://api-ninjas.com/register.
2. CLI: `cd apps/cli && go build -o whatever . && ./whatever config set-key <KEY> && ./whatever`
3. Run it 5–10 times. Expect a different category each time and one quote per
   run. Check the footer says `SOURCE: API NINJAS`.
4. Remove the network (`--offline`) and confirm the same binary prints a cached
   quote with `SOURCE: CACHE`.
5. Android: `cd apps/mobile && flutter run`, Settings → paste key → save, then
   open each of the three moods and press "Another" once per mood.
6. Force a provider failure (airplane mode) and confirm the `OFFLINE · CACHED`
   badge, not a crash or a fake quote.
7. Record what was observed: date, platform versions, any upstream field that
   differs from [api-integration.md](../architecture/api-integration.md).

If the upstream payload shape differs, fix the contract and both adapters
together — do not patch one client only.

## Done

| Area | State |
|---|---|
| Shared contract for domain, moods, cache, errors | done, `docs/architecture/CONTRACTS.md` |
| Go CLI: fetch, cache, render, spinner, flags, config, exit codes | done |
| Flutter Android app: home, quote, settings, cached badge, copy/share | done |
| 20-category registry and three mood pools | done |
| Normalization + SHA-256 cache identity | done |
| SQLite schema, dedupe, random pick, cache fallback | done |
| Error taxonomy and actionable copy on both clients | done |
| Reduced motion, semantics labels, AA-targeted palettes | done |
| Unit + widget + cache tests, device smoke test scaffold | done |
| This documentation set | done |

Evidence for each row is linked from
[product-spec.md](../product/product-spec.md#definition-of-done).

## Candidate next work (not started)

Each item needs a decision before code; none is implied by the MVP.

| Candidate | Trigger |
|---|---|
| Release signing config | Before any distribution. `build.gradle.kts` currently signs release with debug keys. |
| Device test run on a low-end Android phone | Before calling the UI done on hardware, not just widget tests. |
| CI: `go test`, `flutter analyze`, `flutter test` | First shared contribution or first regression. |
| DB migration path (`onUpgrade`, guarded `ALTER TABLE`) | First schema change. Today `version: 1` + `CREATE IF NOT EXISTS` only. |
| Explicit `--offline` equivalent in the app | If users ask for a forced-offline mode; today it is fallback-only. |
| History or favorites | Product decision, not a technical gap. Changes the "one quote, leave" premise. |
| iOS target | Requires an Apple toolchain and a separate key-storage review. |

## Out of scope

Excluded by the MVP definition, not deferred:

- Accounts, auth, sync, or any backend.
- Multiple quotes per request, pagination, premium API parameters
  (`limit`, `offset`, `safe`, `quoteauthors`).
- Retries, background refresh, scheduled notifications.
- Mood selection or an interactive TUI in the CLI.
- Localization; UI copy is English only.
- Feed, search, category browser, social sharing beyond the system share sheet.

Related: [setup.md](setup.md), [../product/product-spec.md](../product/product-spec.md).
