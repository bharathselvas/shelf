# Shelf — project handoff

Updated 2026-11-05.

## Product and architecture

Shelf is an Android-first Flutter reading tracker. **SQLite is the only
reader-data backend.** There are no accounts, Supabase, cloud storage, or sync.
Google Books may be used for public book discovery; it does not require Google
sign-in. All books a reader saves, progress, sessions, goals, settings, profile,
and per-book content remain on-device.

```text
features/**/presentation → app/state (ShelfState) → domain/repositories
                                                     ↑
                                             data/local (SQLite)
                                             data/google_books (discovery)
```

- `lib/domain/` is pure Dart, with no Flutter or storage imports.
- `ShelfBook` owns progress invariants; `Book` is immutable.
- `ShelfState` validates legal transitions and reports repository failures
  without throwing them into widgets.
- `ShelfApp.state` is required. Tests construct state through
  `test/test_state.dart`.
- No Riverpod, Bloc, GetIt, Freezed, cloud backend, or UI kit.
- SQLite schema version is 4; JSON transfer format is v3 and reads v1–v3.
- Read [AGENTS.md](AGENTS.md), the approved UI baseline, and the Android quality
  checklist before making changes.

## Verification

```bash
export PATH="$HOME/flutter/bin:$PATH"
flutter analyze
flutter test
flutter test test/narrow_layout_sweep_test.dart
```

The regular suite is hermetic. Google Books live tests require network access
and are skipped unless explicitly enabled with `--run-skipped`.

## Environment notes

- Flutter is installed at `~/flutter/bin`.
- Android SDK platform tools are at `~/Android/Sdk/platform-tools`.
- App id: `app.shelf.reader`.
- A debug APK can be built with `flutter build apk --debug`.
- Release signing credentials must be provided outside version control via
  ignored `android/key.properties` or `SHELF_KEYSTORE_*` environment variables.
- Installing a differently signed APK may require uninstalling the current app,
  which deletes its local data. Back up `app_flutter/shelf.db` first.
- The database is not app-encrypted. Export files are plaintext JSON.

## UI and repository conventions

- UI is approved and frozen except for explicit user-authorized fixes.
- Use `context.c.*`, `AppTextStyles.*`, `AppSpacing.*`, and `AppRadii.*`.
- Keep retryable load failures honest; a failed read is never a zero.
- Confirm destructive actions and state the data that will be lost.
- Do not commit or discard user changes unless explicitly asked.
