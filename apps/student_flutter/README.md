# Student app (Flutter, Android)

Unofficial UKSSSC exam-preparation app. Hindi-first UI, Material 3 (`material_ui`), Riverpod,
go_router. See `../../docs/` for the architecture and `../../docs/DECISIONS.md` (D13–D18).

```bash
cp env/example.json env/dev.json        # SUPABASE_URL + public anon/publishable key only
flutter pub get
flutter analyze && flutter test
flutter run --dart-define-from-file=env/dev.json
flutter build apk --release --dart-define-from-file=env/prod.json   # needs android/key.properties for a distributable build
```

Structure: `lib/core` (config, theme, router, providers, l10n, secure screen), `lib/data`
(API clients, models, local SQLite/notes + pending-answer store), `lib/domain` (exam session state
machine, server-synced timer, palette, notes sync), `lib/features/*` (screens).

The app never receives answer keys before an attempt is finalized and never computes scores.
Devanagari renders with Android's system Noto Sans Devanagari; bundle a licensed font in
`assets/fonts` and declare it in `pubspec.yaml` if a consistent typeface is required.
