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
- The interface labels its own limits: cached quotes say `OFFLINE · CACHED`;
  missing keys produce an actionable screen, not a fake quote.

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

The CLI has no mood selection in the MVP. It draws one category at random from
the full registry and sends it as `categories=<tag>` (one tag per request, per
the AND rule above). Its spinner copy is the `fuck` loading line, hard-coded in
`cmd/root.go`.

## MVP scope

In:

| Capability | Mobile | CLI |
|---|---|---|
| Fetch one quote from API Ninjas | yes | yes |
| Mood selection | 3 presets | no |
| "Another" / next quote | yes | re-run the command |
| Copy | yes | no (stdout is copyable) |
| Share sheet | yes | no |
| Local SQLite cache | yes | yes |
| Explicit cached marker | yes | yes |
| Offline read of cache | via fallback only | `--offline` |
| API key setup | Settings screen, keystore | `config set-key`, env var |

Out of MVP. These have no code path today; adding one is a new decision, not a
completion of existing work:

- Accounts, sync, backend, or any server-side component.
- Favorites, history browsing, search, category browser.
- Multiple quotes per request, pagination, premium API parameters.
- Retries, request queues, background refresh.
- Mood selection or interactive TUI in the CLI.
- iOS build (no `ios/` target exists).
- Localization; UI copy is English only.
- CI pipeline and signed release builds.

## Definition of Done

| Area | Status | Evidence |
|---|---|---|
| Shared behavior contract | done | [CONTRACTS.md](../architecture/CONTRACTS.md) |
| Domain model + content hash | done | `apps/cli/internal/domain`, `lib/features/quote/domain` |
| Mood presets + 20-category registry | done | `mood_preset.dart`, `category_registry.dart`, `internal/quote` |
| API client + error taxonomy | done | `ninjas.go`, `ninjas_client.dart`, both test suites |
| SQLite cache + dedupe + random pick | done | `sqlite.go`, `sqflite_quote_cache.dart` |
| Mobile UI (home, quote, settings) | done | `features/*/presentation` |
| CLI UI (render, spinner, flags) | done | `internal/ui`, `cmd/root.go` |
| Reduced motion + accessibility labels | done | `motion.dart`, `MoodCard`, `CachedBadge` widget tests |
| Live API call verified with a real key | deferred | no recorded run on either platform |
| Physical device test run | deferred | only widget/integration scaffolding |
| Release signing | deferred | `build.gradle.kts` signs release with debug keys |

## Success signal

The only MVP success test: with a real key, each mood returns a readable quote
in under a second on a phone, and the CLI prints one quote per invocation. See
[../development/roadmap.md](../development/roadmap.md).
