# Development Setup

## Prerequisites

| Tool | Version used | Check |
|---|---|---|
| Go | 1.26 | `go version` |
| Flutter | 3.38.5 stable | `flutter --version` |
| Android SDK | via Flutter toolchain | `flutter doctor` |
| API Ninjas key | free tier | https://api-ninjas.com/register |

## CLI

```bash
cd apps/cli
go build -o whatever .
./whatever config set-key <YOUR_KEY>     # writes ~/.config/whatever/config.toml (0600)
./whatever
```

Env override wins over the file: `WHATEVER_API_KEY=<KEY> ./whatever`

Other commands and flags:

```bash
./whatever config show                     # path + whether a key is set (never the key)
./whatever --offline                       # cache only, no network
./whatever --plain                         # no color, ASCII punctuation
./whatever --no-spinner
./whatever --db /tmp/test.db               # alternate cache
./whatever --timeout 5s
./whatever version
```

Exit codes: `0` quote shown (fresh or cached), `1` provider failed and cache empty,
`2` configuration error with nothing to show.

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

First launch: home screen -> gear icon -> paste the API key -> Save. The key lives in
`flutter_secure_storage`; nothing is written to source or build files.

Build and verify:

```bash
flutter analyze
flutter test
flutter build apk --debug   # build/app/outputs/flutter-apk/app-debug.apk
```

## Testing without a key

Both apps handle the no-key case without a network call: CLI prints the
`config set-key` hint, Android shows an actionable state that links to Settings.
Provider decoding is covered by unit tests with fake HTTP responses, so the
suite runs offline.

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

- [ ] `whatever` prints a quote; spinner only on a TTY.
- [ ] `whatever --plain | cat -v` has no ANSI escape sequences.
- [ ] Disconnect network -> `whatever` serves a cached quote marked `SOURCE: CACHE`.
- [ ] Android: each mood shows its own palette and loading copy.
- [ ] Android: "Another" re-fetches in the same mood.
- [ ] Android: airplane mode -> cached quote labelled offline; empty cache -> empty state.
- [ ] Android: system "remove animations" on -> transitions collapse, loops stop.

## Known limitations

- The live API is not exercised by automated tests (no key in CI); adapters are
  verified against the documented response shape.
- No test device run is automated; motion was validated in the widget test suite
  and manually on device.
- `ORDER BY RANDOM()` is a full scan. Acceptable for a personal cache; revisit past
  roughly 100k rows.
- The Quotes API free tier is rate limited per key; 429 falls back to cache.
