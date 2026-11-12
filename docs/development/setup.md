# Development Setup

## Prerequisites

| Tool | Version used | Check |
|---|---|---|
| Go | 1.26 | `go version` |
| Flutter | 3.38.5 stable | `flutter --version` |
| Android SDK | via Flutter toolchain | `flutter doctor` |
| API Ninjas key | free tier | https://api-ninjas.com/register |
| Azure Translator resource | free `F0` tier is enough | https://portal.azure.com → "Translator" |

Both keys are per-developer. Nothing is bundled, committed, or shared.

## Azure resource setup

1. Azure portal → **Create a resource** → **Translator** (single-service
   resource; a multi-service "Azure AI services" resource also works, but its
   key/region pair must come from that resource).
2. Pick a region and note it — e.g. `southeastasia`, `eastus`. It is required
   for a regional resource and must be omitted for a global one.
3. After deployment, open **Keys and Endpoint**. Copy **KEY 1** and the region.
4. Optional: check the free tier quota under **Pricing tier**. Exhausted trial
   quota returns HTTP `403`, which the clients classify as
   `invalidCredentials`, i.e. "no translation" and nothing worse.

You do not need the endpoint URL: both clients hard-code
`https://api.cognitive.microsofttranslator.com`. Only key + region are
configuration.

## CLI

```bash
cd apps/cli
go build -o whatever .
./whatever config set-key <API_NINJAS_KEY>        # keyring, else ~/.config/whatever/config.toml (0600)
./whatever config set-azure-key <AZURE_KEY>       # keyring, else the same file
./whatever config set-azure-region southeastasia  # non-secret, always the file
./whatever config set-language id                 # non-secret, defaults to id anyway
./whatever
```

`config show` reports state and the effective backend, never a value:

```text
config: /home/you/.config/whatever/config.toml
api key: set (keyring)
azure key: not set
azure region: (global)
translation language: id
```

| Command | Effect |
|---|---|
| `config set-key <KEY>` | Stores the API Ninjas key. Empty value is rejected with exit `2`. |
| `config set-azure-key <KEY>` | Stores the Azure Translator key. Same rules. |
| `config set-azure-region <REGION>` | Writes `azure_region`. `config set-azure-region ""` clears it (global resource). |
| `config set-language <CODE>` | Validates against the 20-code registry, writes `translation_language`. Unknown code → exit `2` and the available list on stderr. |
| `config show` | Path, credential state + backend, region, language. |

### Credential resolution

Secrets: **env > OS keyring > file**.

| Value | Env | Keyring user | File field (`config.toml`, 0600) |
|---|---|---|---|
| API Ninjas key | `WHATEVER_API_KEY` | `api_ninjas` | `api_key` |
| Azure key | `WHATEVER_AZURE_KEY` | `azure_translator` | `azure_key` |
| Azure region | `WHATEVER_AZURE_REGION` | — | `azure_region` |
| Translation language | `WHATEVER_TRANSLATION_LANGUAGE` | — | `translation_language` |

Keyring means the OS Secret Service, service name `whatever`. When it is
unavailable (no session bus, headless shell, container, CI) `keyring.Get`/
`keyring.Set` fail and the key silently falls back to the same 0600 file. Set
`WHATEVER_NO_KEYRING=1` to force the file path on purpose — that is what the Go
tests do.

Storing a key in the keyring clears any stale copy from the file, so exactly one
backend holds it. Region and language are not secrets: they always live in the
file, so they survive a machine with no keyring.

```bash
WHATEVER_API_KEY=<KEY> ./whatever                     # env wins, nothing written
WHATEVER_TRANSLATION_LANGUAGE=ja ./whatever           # one-off language
WHATEVER_NO_KEYRING=1 ./whatever config set-key <KEY> # force the 0600 file
```

### Other flags

```bash
./whatever --offline                       # cache only: no API Ninjas, no Azure
./whatever --plain                         # no color, ASCII punctuation
./whatever --no-spinner
./whatever --db /tmp/test.db               # alternate cache
./whatever --timeout 5s                    # whole-run budget, default 8s
./whatever version
```

`--offline` reads cached translations and prints them; it never calls Azure. The
same is true when no API Ninjas key is configured: the run is treated as offline.

Exit codes: `0` quote shown (fresh or cached), `1` provider failed and cache empty,
`2` configuration error with nothing to show. A translation failure never changes
the exit code.

Verify:

```bash
gofmt -l .
go vet ./...
go test -count=1 -race ./...
```

## Android

```bash
cd apps/mobile
flutter pub get
flutter run                # device/emulator attached
```

First launch: home screen → gear icon → fill the sections in order.

| Section | What to enter |
|---|---|
| APPLICATION | Nothing — `English` is fixed and read-only. |
| QUOTE PREFERENCES | Tap `Quote Translation Language` → pick from the 20-item sheet. Default `id`. |
| API CONFIGURATION | Paste the API Ninjas key → `Save key`. Paste the Azure key → `Save key`. Paste the region (e.g. `southeastasia`) → `Save region`; skip it for a global resource. |

Storage keys in `flutter_secure_storage`:

| Key | Content |
|---|---|
| `api_ninjas_api_key` | API Ninjas key |
| `azure_translator_key` | Azure Translator key |
| `azure_translator_region` | Region, optional |
| `quote_target_language` | Azure `to` code, default `id` |

Nothing is written to source or build files. A saved secret is never rendered:
the field stays empty with the hint `Saved — type a new value to replace it.`

Build and verify:

```bash
flutter analyze
flutter test
flutter build apk --debug   # build/app/outputs/flutter-apk/app-debug.apk
```

Tests that touch credentials override the store with an in-memory fake
(`test/support/fakes.dart`); the secure-storage plugin is never invoked in unit
tests.

## Testing without a key

Both apps handle the no-key case without a network call: CLI prints the
`config set-key` hint, Android shows an actionable state that links to Settings.
Provider and translator decoding are covered by unit tests with fake HTTP
responses (a local `httptest` server on Go, a fake `HttpClientAdapter` on Dart),
so both suites run fully offline.

## App icon and splash

Both are generated from the real logo at `assets/logo.png` (repo root) by a
committed script, so they can be regenerated after a logo change:

```bash
cd apps/mobile
python3 tool/generate_brand_assets.py
```

The generator never crops: it contains the whole square logo on a `#000000`
canvas (the logo's own background), so letterbox margins are invisible and
launcher masks only clip black.

| Output | Source size | Used by |
|---|---|---|
| `mipmap-*/ic_launcher.png` | 48dp, logo 46dp | launchers below Android 8 |
| `mipmap-*/ic_launcher_round.png` | 48dp, logo 34dp | round-mask launchers |
| `mipmap-*/ic_launcher_foreground.png` | 108dp canvas, logo 72dp | adaptive icon (`mipmap-anydpi-v26`) |
| `drawable-*/splash_logo.png` | 160dp | `launch_background.xml` (pre-Android 12) |
| `drawable-*/splash_icon.png` | 288dp canvas, logo 160dp | `values*-v31/styles.xml` (Android 12+) |

## Verification checklist

Quote path:

- [ ] `whatever` prints a quote; spinner only on a TTY.
- [ ] `whatever --plain | cat -v` has no ANSI escape sequences.
- [ ] Disconnect network → `whatever` serves a cached quote marked `offline · cached`.
- [ ] Android: each mood shows its own palette and loading copy.
- [ ] Android: "Another" re-fetches in the same mood.
- [ ] Android: airplane mode → cached quote labelled offline; empty cache → empty state.
- [ ] Android: system "remove animations" on → transitions collapse, loops stop.

Translation path:

- [ ] CLI with both keys: one run prints the original, a `─` rule, then the `id` translation.
- [ ] `./whatever config set-language ja` then re-run the same cached quote: the Japanese translation appears below the original.
- [ ] `./whatever --offline` prints a cached translation and makes no request (check with a proxy or `strace -e trace=connect`).
- [ ] `WHATEVER_AZURE_KEY=garbage ./whatever` with a cache miss: the quote still prints, no banner, exit code unchanged.
- [ ] Wrong Azure key: quote still prints, no banner, no exit-code change.
- [ ] `./whatever config set-language en`: no translation block at all.
- [ ] Android: translation appears a beat after the original, below a hairline, muted italic, with no label.
- [ ] Android: switch the language in Settings with a quote on screen → the old translation disappears and the new one fades in; never two languages at once.
- [ ] Android: copy with a translation shown → clipboard contains quote, author, translation, no language tag.
- [ ] Android: airplane mode after one successful translation → the cached translation still appears.
- [ ] Android: upgrade an install from the previous build → existing quotes survive and translations work (DB goes v1 → v2).

## Known limitations

- Neither production API is exercised by automated tests. There is no key in CI;
  the quote and translation adapters are verified against a local server / fake
  adapter and the documented response shapes. A live-key smoke test is the first
  roadmap item ([roadmap.md](roadmap.md)).
- The keyring path is untested in CI: every Go test sets `WHATEVER_NO_KEYRING=1`,
  so keyring go/fallback logic is only verified by hand on a desktop session.
- No retries anywhere. A translation failure stays a missing translation for that
  render; the next quote or language change may succeed.
- The Azure client does not verify the `to` field in the response, and does not
  chunk long text: one quote per request, 1 MiB response cap on the CLI.
- `ORDER BY RANDOM()` is a full scan. Acceptable for a personal cache; revisit past
  roughly 100k rows.
- The Quotes API free tier is rate limited per key; 429 falls back to cache.
