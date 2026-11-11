# Architecture

## Shape

One monorepo, two independent clients, zero backend. Each client talks directly
to API Ninjas over HTTPS with its own API key.

```
projects/whatever/
  apps/cli/            Go 1.26 CLI
    main.go            process entry: os.Exit(cmd.Execute())
    cmd/               Cobra root, config + version subcommands, flags
    internal/domain/   Quote, normalization, content hash, UUID
    internal/provider/ API Ninjas HTTP adapter + typed errors
    internal/cache/    SQLite repository
    internal/service/  fetch → store → cache fallback
    internal/quote/    category registry + normalization of tags
    internal/ui/       quote renderer + braille spinner
    internal/config/   XDG paths, TOML key load/store
  apps/mobile/         Flutter 3.38 / Dart ^3.10.4, Android target
    lib/app/           MaterialApp, router, theme, motion tokens
    lib/core/          network, database, storage, design system
    lib/features/      mood, quote, settings
  docs/                product, architecture, design, development
```

There is no shared library and no code generation between Go and Dart. The
shared artifact is behavior, written once in
[CONTRACTS.md](CONTRACTS.md) and implemented twice.

## Layering

### CLI (Go)

```
cmd ──► service ──► provider ──► (HTTP)
 │         │
 │         ├────► cache ───────► (SQLite)
 │         └────► domain
 ├────► ui        (presentation only, no I/O decisions)
 └────► config    (paths + key; no network)
```

- `cmd` owns flags, exit codes, terminal capability detection, and wiring.
- `service` decides network vs cache and never prints.
- `provider` maps HTTP status to a typed `Kind`; it never echoes response bodies.
- `cache` owns SQL only; it has no knowledge of errors or UX.
- `ui` is a pure renderer (`Render`) plus a spinner that owns a goroutine.
- Packages are `internal/`; the CLI is not a library.

### Mobile (Flutter)

```
presentation ──► application ──► domain
      │               │
      │               ├──► data (implements cache contract)
      │               └──► core/network, core/storage
      └──► core/design_system, app/theme
```

- `presentation`: screens and widgets. Holds transient UI state only
  (loading, copied, refresh in flight).
- `application`: `QuoteService` plus Riverpod providers. Owns the fetch and
  fallback policy. Providers are the DI seam used by tests.
- `domain`: `Quote`, `MoodPreset`, category registry, failure enum, hash rule.
  No Flutter imports.
- `data`: `SqfliteQuoteCache` behind the `QuoteCache` interface.
- `core`: infrastructure and reusable widgets; no product flow.
- `app`: composition root — router, theme, routes.

Feature folders do not import each other's presentation. `quote` reads
`mood/domain`; `settings` reads `quote/application` providers.

## Dependencies and rationale

### Go (`apps/cli/go.mod`)

| Module | Why |
|---|---|
| `spf13/cobra` | Subcommands (`config set-key`, `config show`, `version`) and typed flags without hand-rolled parsing. |
| `charmbracelet/lipgloss` | Display-width measurement and ANSI styling that can be fully disabled. |
| _(none)_ | The spinner is 8 braille frames on a 100 ms ticker. `bubbles` would drag in `bubbletea`, whose `init()` probes the terminal and stalled startup ~5 s on silent ptys. |
| `modernc.org/sqlite` | Pure-Go SQLite: no cgo, single static binary. |
| `pelletier/go-toml/v2` | Small, strict TOML parser for `config.toml`. |
| `golang.org/x/term` | TTY detection and terminal width. |

### Dart (`apps/mobile/pubspec.yaml`)

| Package | Why |
|---|---|
| `flutter_riverpod` | Provider graph and per-test overrides; no global singletons. |
| `dio` | Timeouts, typed `DioException`, swappable `HttpClientAdapter` for tests. |
| `sqflite` | Platform SQLite with the same schema as the CLI. |
| `flutter_secure_storage` | Android Keystore-backed storage for the API key. |
| `share_plus` | System share sheet; no custom share UI. |
| `crypto` | `sha256` for the cache identity rule. |
| `sqflite_common_ffi` (dev) | Runs the real cache against SQLite in unit tests. |
| `integration_test` (dev) | Device smoke test harness. |

## Decisions

| ID | Decision | Rationale |
|---|---|---|
| D1 | SQLite per app, no shared DB or sync | Each client is self-contained offline; a shared store would require a backend. |
| D2 | Exactly one category per request | API `categories` uses AND semantics; two tags usually return nothing. |
| D3 | No premium parameters (`limit`, `offset`, `safe`, `quoteauthors`) | Key may be free-tier; default result count of 1 is sufficient. |
| D4 | Key in platform storage: Android Keystore via `flutter_secure_storage`, `0600` TOML on CLI | No secret in source, build config, URL, or logs. Android protects at rest per app sandbox, not against a rooted or compromised device, and Android Auto Backup may include the encrypted blob. |
| D5 | Plain-token `config.toml` on CLI, env var wins | Terminal tools have no keystore; file mode `0600` plus env override is the honest limit. |
| D6 | No `go_router`; `onGenerateRoute` with three named routes | Three routes do not justify a routing package or its state model. |
| D7 | Native animations only (`AnimatedScale`, `AnimatedSwitcher`, `PageRouteBuilder`, `CustomPainter`) | No animation dependency, no blurred layers, cheap on low-end Android. |
| D8 | Hand-rolled spinner instead of the Charmbracelet stack | Only a loading indicator is needed. `bubbles`/`bubbletea` cost 6 transitive deps and a terminal-probe stall; the binary imports `lipgloss` only. |
| D9 | Cache write failure never blocks showing a quote | A readable quote beats a persistence guarantee; next fetch can retry the write. |

Related: [domain-model.md](domain-model.md), [api-integration.md](api-integration.md),
[database.md](database.md), [../design/design-system.md](../design/design-system.md).
