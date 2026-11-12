# Whatever. — Product Spec

## Vision

One quote, chosen for the mood you are in. No feed, no account, no algorithm
loop. You open it, read one thing, leave.

Target user: one person on their own phone or terminal. The product is personal
software; it is not a social product and has no growth surface.

## Personality

- Dry, unsentimental, brief. "Life happens. Whatever." is the positioning.
- Never motivational-poster tone. The app does not coach, streak, or celebrate.
- Editorial voice in type and color, not in copy volume.
- The interface labels its own limits: cached quotes say `offline · cached`;
  missing keys produce an actionable screen, not a fake quote.
- Nothing technical appears on the result view. No language codes, no provider
  names, no "translated by".

## Moods

Mood is a product concept. The API only knows categories; a mood is a pool of
categories with its own palette, intent, and loading copy.

| Mood id | Label | Description (UI) | Intent | Palette | Loading copy |
|---|---|---|---|---|---|
| `fuck` | FUCK | Life's being difficult. | Vent. Acknowledge the day without fixing it. | Charcoal + muted burgundy | Finding the words you might need... |
| `thank_god` | THANK GOD | Something feels right. | Mark a good moment without making it a milestone. | Warm cream + sage | A little reminder of the good things... |
| `guess_what` | GUESS WHAT | Surprise me. | No stated need; widen the pool to all 20 categories. | Blue + lavender | Let's see what life has for you... |

Category pools are defined in [domain-model.md](../architecture/domain-model.md).
`guess_what` uses the full registry, not a curated subset.

The CLI runs the same three moods. On an interactive terminal it shows an inline
selector before anything is fetched: the three labels in fixed order, each with
its description, plus one hint line. No numeric selection, no full-screen
program.

| Key | Result |
|---|---|
| `↑` / `↓` (or `k` / `j`) | Move the highlight. Wraps at both ends. |
| `Enter` | Confirm the highlighted mood and fetch it. |
| `Esc` / `Ctrl+C` | Quit before printing. Exit code `0`, no quote, no error. |
| Any other key | Ignored. |

When the output is not a usable TTY (`whatever | cat`, a redirect, `--plain`,
`TERM=dumb`) the selector is skipped, `guess_what` is used, and nothing waits
for input. Either way the request carries one random category from the chosen
mood's pool — exactly one tag per request, because upstream `categories` uses
AND semantics ([CONTRACTS.md](../architecture/CONTRACTS.md) §3) — and the
loading line is that mood's own copy from the table above. `--offline` still
shows the selector; it only skips the network.

The mood changes the accent and the loading copy, never the quote block's
structure. Details in
[design-system.md](../design/design-system.md#cli-result-layout).

## Translation

Quotes arrive from API Ninjas in English. The product shows them in the
user's chosen language when it can, without ever hiding the original.

| Rule | Behavior |
|---|---|
| Original is canonical | The English quote is always shown, first and dominant. A translation never replaces it. |
| Default quote language | `id` (Indonesian). Selected from a closed list of 20 codes. |
| Source language | `en`, fixed. Not configurable. |
| Application language | English, fixed, read-only. Translation applies to quote content only. |
| Failure is silent | A missing/expired Azure key, a rate limit, or an unreachable service produces no error banner. The original quote stands alone. |
| Offline | Cached translations are shown; nothing is fetched. |
| Cached quote | Translation applies unchanged to a cached quote, labelled `offline · cached` as before. |
| Language switch | The displayed quote re-resolves in the new language; a translation in the old language is never left on screen. |
| Target = English | No request, no stored row; the original is the whole answer. |

Presentation contract (details in
[design-system.md](../design/design-system.md#quote-result)): original at full
weight, author once under it, then a hairline and the translation in muted
italic. Copy and share include both versions when a translation is on screen:

```text
"The only way out is through."

— Robert Frost

Satu-satunya jalan keluar adalah menembusnya.
```

No language tags, no per-version labels.

The CLI wires translation into the same run: it prints the translation below the
hairline when one is cached or resolved, and prints nothing extra when not.
`--offline` and a missing API Ninjas key both skip translation as well as the
fetch.

## Settings

Mobile settings has three sections, in this order:

| Section | Contents |
|---|---|
| APPLICATION | `Application language` = `English`, read-only value row, with the helper "The app is not translated. Only quote content can be translated." |
| QUOTE PREFERENCES | `Quote Translation Language` row opening a 20-item language sheet, plus the helper that it does not change the application language. |
| API CONFIGURATION | API Ninjas key field, Azure Translator key field, optional Azure region field, each with Save and (when set) Clear; links to register and to Azure Translator docs. |

A stored secret is never rendered: the field stays empty and its hint reads
`Saved — type a new value to replace it.`

CLI equivalent: `whatever config set-key`, `set-azure-key`, `set-azure-region`,
`set-language`, `show`. See [../development/setup.md](../development/setup.md).

## MVP scope

In:

| Capability | Mobile | CLI |
|---|---|---|
| Fetch one quote from API Ninjas | yes | yes |
| Mood selection | 3 presets | 3 presets, inline arrow-key selector on a TTY; `guess_what` otherwise |
| "Another" / next quote | yes | re-run the command |
| Copy (both versions when translated) | yes | no (stdout is copyable) |
| Share sheet (both versions when translated) | yes | no |
| Local SQLite cache | yes | yes |
| Explicit cached marker | yes | yes |
| Offline read of cache | via fallback only | `--offline` |
| Quote translation via Azure Translator | yes | yes |
| Translation language setting (20 codes, default `id`) | Settings | `config set-language` |
| API key setup | Settings screen, keystore | `config set-key`, env var |
| Azure credentials | Settings screen, keystore | `config set-azure-key`, keyring or file |

Out of MVP. These have no code path today; adding one is a new decision, not a
completion of existing work:

- Accounts, sync, backend, or any server-side component.
- Favorites, history browsing, search, category browser.
- Multiple quotes per request, pagination, premium API parameters
  (`limit`, `offset`, `safe`, `quoteauthors`).
- Retries, request queues, background refresh, translation prefetch.
- Translation providers other than Azure; a provider abstraction layer.
- Auto language detection or OS-locale-driven language selection.
- Translating UI copy; editing or correcting a stored translation.
- A general interactive TUI beyond the one-shot mood selector: no full-screen
  mode, no navigation, no history view.
- iOS build (no `ios/` target exists).
- CI pipeline and signed release builds.

## Definition of Done

| Area | Status | Evidence |
|---|---|---|
| Shared behavior contract | done | [CONTRACTS.md](../architecture/CONTRACTS.md) |
| Domain model + content hash | done | `apps/cli/internal/domain`, `lib/features/quote/domain` |
| Mood presets + 20-category registry | done | `mood_preset.dart`, `category_registry.dart`, `internal/quote`, `internal/mood` |
| CLI mood selector, inset layout, mood accents | done | `internal/mood/selector.go`, `internal/ui/{layout,loading,render}.go`, selector/layout/loading tests |
| API client + error taxonomy | done | `ninjas.go`, `ninjas_client.dart`, both test suites |
| SQLite cache + dedupe + random pick | done | `sqlite.go`, `sqflite_quote_cache.dart` |
| Azure Translator client + 6-kind failure taxonomy | done | `internal/translation`, `azure_translator_client.dart`, `azure_test.go`, `azure_translator_client_test.dart` |
| Closed 20-language registry, default `id` | done | `translation/languages.go`, `translation_language.dart`, registry tests both sides |
| Two-phase translation, cached per (quote, language) | done | `service.go`, `translation_service.dart`, `service_test.go`, `translation_service_test.dart` |
| `quote_translations` table + v1→v2 migration | done | `sqlite.go`, `app_database.dart`, `app_database_migration_test.dart` |
| Credential storage: keyring/0600 CLI, keystore mobile | done | `internal/config`, `credential_store.dart`, `config_test.go` |
| Content-first result with translation | done | `internal/ui/render.go`, `quote_screen.dart`, `render_test.go`, `quote_screen_test.dart` |
| Live API call verified with a real key | deferred | no recorded run on either platform |
| Live Azure call verified with a real key | deferred | adapters verified against a local test server only |
| Physical device test run | deferred | only widget/integration scaffolding |
| Release signing | deferred | `build.gradle.kts` signs release with debug keys |

## Success signal

The only MVP success test: with real keys, each mood returns a readable quote in
under a second on a phone, the CLI prints one quote per invocation, and the
translation appears below the original without delaying it. See
[../development/roadmap.md](../development/roadmap.md).
