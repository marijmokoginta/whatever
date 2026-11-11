# Whatever.

Life happens. Whatever.

Personal life companion app. CLI + Android, one monorepo, no backend.

```bash
cd apps/cli && go build -o whatever . && ./whatever
```

```bash
cd apps/mobile && flutter run
```

## Layout

```
apps/cli      Go CLI (Cobra, Lip Gloss, SQLite)
apps/mobile   Flutter app (Riverpod, Dio, sqflite)
docs          product, architecture, design, development
```

## Before first run

Get a key at https://api-ninjas.com/register.

CLI: `whatever config set-key <KEY>` or `export WHATEVER_API_KEY=...`
Android: app -> Settings -> paste key (stored in secure storage).

Behavior contract (domain, categories, cache, errors) is in
[docs/architecture/CONTRACTS.md](docs/architecture/CONTRACTS.md).
