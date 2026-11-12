# Architecture

## Shape

One monorepo, two independent clients, zero backend. Each client talks directly
to API Ninjas (quotes) and Azure Translator (translation) over HTTPS with its own
user-provided keys.

```
projects/whatever/
  apps/cli/              Go 1.26 CLI
    main.go              process entry: os.Exit(cmd.Execute())
    cmd/                 Cobra root, config + version subcommands, flags
    internal/domain/     Quote, Translation, normalization, content hash, UUID
    internal/mood/       three presets (CONTRACTS §2), accent theme, inline selector
    internal/provider/   API Ninjas HTTP adapter + typed errors
    internal/translation/Azure Translator adapter + closed language registry
    internal/cache/      SQLite repository (quotes + quote_translations)
    internal/service/    fetch → store → cache fallback → translation resolve
    internal/quote/      category registry + normalization of tags
    internal/ui/         inset layout, loading line, quote renderer
    internal/config/     XDG paths, TOML, keyring credential resolution
  apps/mobile/           Flutter 3.38 / Dart ^3.10.4, Android target
    lib/app/             MaterialApp, router, theme, motion tokens
    lib/core/            network (ninjas, azure), database, storage, design system
    lib/features/        mood, quote, settings
  docs/                  product, architecture, design, development
```

There is no shared library and no code generation between Go and Dart. The
shared artifact is behavior, written once in [CONTRACTS.md](CONTRACTS.md) and
implemented twice.

## Layering

### CLI (Go)

```
cmd ──► service ──► provider ──► (API Ninjas)
 │         │
 │         ├────► cache ───────► (SQLite)
 │         ├────► domain
 │         └────► translation ─► (Azure Translator)
 ├────► mood      (presets + inline selector)
 ├────► ui        (presentation only, no I/O decisions)
 └────► config    (paths + credentials; no network)
```

- `cmd` owns flags, exit codes, terminal capability detection, and wiring. It
  always wires translation so a cached translation prints without any Azure key;
  a missing key only suppresses the request.
- `service` decides network vs cache, then resolves the translation, and never
  prints. `WithCategories` narrows its random pick to a mood pool; an empty pool
  keeps the full registry.
- `provider` and `translation` each map HTTP status to a typed kind; neither
  echoes response bodies.
- `translation` also owns the closed language registry (`Languages`, `Valid`,
  `Default = "id"`, `Source = "en"`). No other package hard-codes a language.
- `cache` owns SQL only; it has no knowledge of errors or UX.
- `mood` owns the three presets (ids, labels, descriptions, loading copy, pools)
  and the accent theme, plus the inline selector. The selector is a pure
  `tea.Model`: no I/O, no alternate screen, no terminal probing.
- `ui` is a pure renderer (`Render`), the inset layout math (`InsetFor`,
  `ContentWidth`), and the loading line. Only `StartLoading` owns a goroutine; it
  is stopped synchronously before the quote prints.
- `config` resolves credentials env → keyring → 0600 file and never returns a
  display string for a secret.
- Packages are `internal/`; the CLI is not a library.

### CLI selector lifecycle

```
runQuote
  ├─ inset = InsetFor(w, h)                     only when stdout is a TTY, not --plain/dumb
  ├─ interactiveTTY()?                          stdin && stdout TTY, not --plain/dumb
  │    ├─ yes → mood.RunSelector(stdin, stdout, color, inset)
  │    │         ├─ Enter      → selected mood
  │    │         ├─ Esc/Ctrl+C → return nil    exit 0, nothing printed
  │    │         └─ error      → warn stderr, keep mood.Default
  │    └─ no  → selected = mood.Default (guess_what)
  ├─ service.WithCategories(selected.Categories)
  ├─ StartLoading(stderr, selected.LoadingCopy, accent)   only if a request will happen
  ├─ svc.Next(ctx, offline)  →  stop()                    synchronous; clears the line
  └─ ui.Render(stdout, ...)                               one print, nothing animated
```

The picker runs before config and cache, so a quit leaves a clean screen and a
broken picker cannot block the quote. The order is always selector → loading →
plain render; only one of the three touches the terminal at a time. Choice of
Bubble Tea v2 and of an inline prompt over a flag is recorded in D17/D18 below.

TTY decisions live in `cmd/root.go` as seams so tests never start a real tea
program or read the real stdin:

| Seam | Default | Gates |
|---|---|---|
| `stdinIsTTY` | `term.IsTerminal(os.Stdin)` | selector |
| `stdoutIsTTY` | `term.IsTerminal(os.Stdout)` | selector, inset layout, colour, `terminalWidth`/`terminalHeight` |
| `stderrIsTTY` | `term.IsTerminal(os.Stderr)` | loading line (written to stderr so `whatever > file` keeps a clean file) |
| `selectMood` | `mood.RunSelector` | replaced wholesale in tests |

`--plain` and `TERM=dumb` disable all three of colour, inset, and the selector;
`NO_COLOR` disables colour and the spinner but not the selector or layout.

### Mobile (Flutter)

```
presentation ──► application ──► domain
      │               │
      │               ├──► data (quote cache, translation cache)
      │               └──► core/network, core/storage
      └──► core/design_system, app/theme
```

- `presentation`: screens and widgets. Holds transient UI state only (loading,
  copied, translation in flight).
- `application`: `QuoteService` (fetch + fallback + two-phase translation),
  `TranslationService` (cache → Azure → persist), and Riverpod providers. The
  providers are the DI seam used by tests.
- `domain`: `Quote`, `Translation`, `TranslationLanguage`, `MoodPreset`,
  category registry, failure enums, hash rule. No Flutter imports.
- `data`: `SqfliteQuoteCache` and `SqfliteTranslationCache` behind the
  `QuoteCache` / `TranslationCache` interfaces.
- `core`: infrastructure and reusable widgets; no product flow.
- `app`: composition root — router, theme, routes.

Feature folders do not import each other's presentation. `quote` reads
`mood/domain`; `settings` writes through `quote/application` providers.

### Azure client isolation

`internal/translation` (Go) and `core/network/azure_translator_client.dart`
(Dart) are the only code that knows the Azure endpoint, headers, body shape, or
status mapping. The rest of each app talks to a `Translator` / `TranslationClient`
seam:

| Platform | Seam | Used by |
|---|---|---|
| Go | `service.Translator` interface | `service.Service.WithTranslation` |
| Dart | `TranslationClient` abstract class | `TranslationService` |

Tests substitute fakes through those seams; no test reaches the network.

## Two-phase translation flow

The original is a precondition, never a casualty. Phase 1 renders it; phase 2
may add a translation.

```
CLI                                   Mobile
runQuote                              QuoteScreen.initState
  ├─ svc.Next(ctx, offline)             ├─ quoteService.next(mood)
  │    ├─ fetch | cache fallback        │    ├─ fetch | cache fallback
  │    └─ withTranslation(q)            │    └─ asPending() if language != en
  │         ├─ cache hit → done         ├─ setState(original)
  │         ├─ en target → done         └─ quoteService.resolveTranslation()
  │         ├─ offline/no key → done         ├─ stored language (default id)
  │         └─ translate → upsert            ├─ translation cache hit → done
  └─ Render(original[, translation])         ├─ no Azure key → done
                                             └─ translate → persist
```

Both phases are sequential in code, and no failure in phase 2 can suppress or
alter phase 1. The two clients differ in *when* phase 1 becomes visible:

| | CLI | Mobile |
|---|---|---|
| Phase 1 visible | after the single render, i.e. after phase 2 finished or failed | immediately, before phase 2 starts |
| Effect of a slow Azure call | prints later, bounded by the remaining `--timeout` budget | output already on screen, translation grows in |

The CLI is one-shot: it resolves the translation before printing so the block
appears once, complete. That single run shares one `--timeout` budget (default
8 s) between the fetch and the translation. Mobile keeps the request timeouts on
the clients themselves (`NinjasClient` 10 s, Azure client 8 s).

## Credentials

| Platform | Secrets | Non-secrets |
|---|---|---|
| CLI | env > OS keyring (service `whatever`, users `api_ninjas` / `azure_translator`) > `config.toml` (0600) | `azure_region`, `translation_language` in the file, env overrides (`WHATEVER_AZURE_REGION`, `WHATEVER_TRANSLATION_LANGUAGE`) |
| Mobile | `flutter_secure_storage` keys `api_ninjas_api_key`, `azure_translator_key` | `azure_translator_region`, `quote_target_language` in the same store |

`WHATEVER_NO_KEYRING=1` forces the file path (used by tests and headless runs).
When a key is stored in the keyring, the stale copy is removed from the file, so
exactly one backend holds a secret. Full table in [CONTRACTS.md](CONTRACTS.md) §8.

## Dependencies and rationale

### Go (`apps/cli/go.mod`)

| Module | Why |
|---|---|
| `spf13/cobra` | Subcommands (`config set-key`, `config set-azure-key`, `config show`, `version`) and typed flags without hand-rolled parsing. |
| `github.com/charmbracelet/lipgloss` v1 | Display-width measurement and ANSI styling that can be fully disabled. Used by the renderer, the selector labels and the loading line. |
| `charm.land/bubbletea/v2` | Inline mood selector: key handling and an in-place repaint without an alternate screen. v2 does no terminal query at package init. |
| `charm.land/bubbles/v2` | `spinner.Dot` frames ticked by our own ticker. No second `tea.Program` is started. |
| `charm.land/lipgloss/v2` (indirect) | Pulled in by `bubbles/v2` for the spinner's own view. Not imported by our code. |
| `github.com/muesli/termenv` | Test-only: `lipgloss.SetColorProfile(termenv.TrueColor)` so accent assertions are stable. |
| `modernc.org/sqlite` | Pure-Go SQLite: no cgo, single static binary. |
| `pelletier/go-toml/v2` | Small, strict TOML parser for `config.toml`. |
| `zalando/go-keyring` | OS Secret Service / Keychain / Credential Manager lookup, so the key need not sit in a file. Falls through on any error. |
| `golang.org/x/term` | TTY detection and terminal width/height. |

Two lipgloss majors coexist on purpose: v1 (`github.com/charmbracelet/lipgloss`)
renders the quote block, selector and loading line, while v2
(`charm.land/lipgloss/v2`) is only reachable through `bubbles/v2`'s spinner view.
Different module paths, so both compile into one binary. Migrating the renderer
to v2 is a separate change, not a requirement of this one.

### Dart (`apps/mobile/pubspec.yaml`)

| Package | Why |
|---|---|
| `flutter_riverpod` | Provider graph and per-test overrides; no global singletons. |
| `dio` | Timeouts, typed `DioException`, swappable `HttpClientAdapter` for tests. Serves both upstreams. |
| `sqflite` | Platform SQLite with the same schema as the CLI. |
| `flutter_secure_storage` | Android Keystore-backed storage for both keys, region, and language. |
| `share_plus` | System share sheet; no custom share UI. |
| `crypto` | `sha256` for the cache identity rule. |
| `sqflite_common_ffi` (dev) | Runs the real cache and migration against SQLite in unit tests. |
| `integration_test` (dev) | Device smoke test harness. |

## Decisions

| ID | Decision | Rationale |
|---|---|---|
| D1 | SQLite per app, no shared DB or sync | Each client is self-contained offline; a shared store would require a backend. |
| D2 | Exactly one category per request | API `categories` uses AND semantics; two tags usually return nothing. |
| D3 | No premium parameters (`limit`, `offset`, `safe`, `quoteauthors`) | Key may be free-tier; default result count of 1 is sufficient. Still never sent, translation changed nothing here. |
| D4 | Key in platform storage: Android Keystore via `flutter_secure_storage`, `0600` TOML on CLI | No secret in source, build config, URL, or logs. Android protects at rest per app sandbox, not against a rooted or compromised device, and Android Auto Backup may include the encrypted blob. |
| D5 | Terminal credentials: env > keyring > plain `config.toml` (0600) | A headless or session-less machine has no Secret Service, so the file must remain a fallback. Env still wins for one-off runs. |
| D6 | No `go_router`; `onGenerateRoute` with three named routes | Three routes do not justify a routing package or its state model. |
| D7 | Native animations only (`AnimatedScale`, `AnimatedSwitcher`, `AnimatedSize`, `PageRouteBuilder`, `CustomPainter`) | No animation dependency, no blurred layers, cheap on low-end Android. |
| D8 | Hand-rolled spinner instead of the Charmbracelet stack | Original MVP call: only a loading indicator was needed and `bubbletea` v1 stalled startup on silent ptys. **Superseded by D19** (Bubbles spinner) once the selector required Bubble Tea; the stall was a v1 defect, see D18. |
| D9 | Cache write failure never blocks showing a quote | A readable quote beats a persistence guarantee; next fetch can retry the write. On mobile the same rule applies to a translation persist; on the CLI a failed translation write only costs that run's translation. |
| D10 | Azure Translator only; no provider framework | One provider, one request shape, one error taxonomy. An interface with one implementation is deferred until a second provider actually exists. |
| D11 | Translation is additive and never blocking | The original renders first from already-resolved data; translation resolution cannot delay, replace, or fail the quote. |
| D12 | Closed language registry (20 Azure `to` codes) | Rejecting unknown codes locally costs nothing and prevents a wasted request; a free-form selection would surface raw upstream 400s. Registry owned by `internal/translation` / `TranslationLanguage`. |
| D13 | Target language = source (`en`) short-circuits | Translating English to English adds a row and a request for no user value. No request, no row, original only. |
| D14 | `--offline` never calls Azure | Offline means no network, both upstreams. A cached translation still prints; a miss stays a miss. Same on mobile when there is no Azure key. |
| D15 | Translation cache keyed by `(quote_id, target_language)`, UNIQUE | One row per quote per language; language switch is a lookup, not an overwrite. Upsert keeps `id` and `translated_at`. |
| D16 | DB schema v1→v2 is additive: `quote_translations` + its unique index | Existing quotes survive untouched. Flutter does it in `onUpgrade` (`oldVersion < 2`); the CLI re-runs `CREATE ... IF NOT EXISTS` on every open, which is idempotent for old files. |
| D17 | Inline `↑/↓ + Enter` selector instead of a `--mood` flag or numeric prompt | A per-run choice belongs on the run, not in remembered config; arrows beat typing a digit, and the picker is one small `tea.Model` with no alternate screen. Non-TTY keeps `guess_what`, so pipes and scripts never block. |
| D18 | Bubble Tea **v2**, never v1; no background-colour query anywhere | v1 ran `lipgloss.HasDarkBackground()` in its package `init`, sending OSC 11 and waiting up to 5 s on terminals that never answer (Linux VT, serial console, plain `script`). v2 removed that init. All CLI accents are explicit hex and body text uses the terminal's own foreground, so nothing we call probes the background. Reintroducing v1 or a background query re-adds the stall. |
| D19 | `bubbles/v2` spinner (Dot, 100 ms) instead of the local braille loop | Housekeeping: one animation loop removed from `internal/ui` now that Bubble Tea is a dependency anyway. The spinner is still driven by our ticker and stopped synchronously, so no second tea program and no animation gate. |

Related: [domain-model.md](domain-model.md), [api-integration.md](api-integration.md),
[database.md](database.md), [../design/design-system.md](../design/design-system.md).
