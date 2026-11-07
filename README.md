# Shelf

Shelf is an Android-first, local-first reading tracker built with Flutter. It
helps readers manage a personal library, record reading sessions, and review
their reading habits.

## What it does

- Stores books, shelf status, progress, profile, preferences, reading sessions,
  goals, notes, bookmarks, quotes, and reviews in SQLite on the device.
- Supports export and restore through a versioned JSON backup.
- Uses Google Books for optional book discovery and metadata. This is public
  book search, not Google sign-in. Search requires internet; saved reader data
  remains available offline.
- Requires no account, cloud backend, or sync service.

## Architecture

```text
features/**/presentation
        ↓
app/state (ShelfState, ChangeNotifier)
        ↓
domain models and repository contracts
        ↑
data/local (SQLite) and data/google_books (book discovery)
```

- `lib/main.dart` wires the local repositories and starts Shelf without an
  account or backend configuration.
- `lib/domain/` contains the pure-Dart models and contracts.
- `lib/data/local/` contains SQLite migrations and repository implementations.
- `lib/data/google_books/` handles remote book discovery only; it does not
  store or sync the reader's library.
- `lib/features/` contains the UI flows.

The SQLite schema is at version 4. See [docs/database-schema.md](docs/database-schema.md)
and [lib/data/local/local_database.dart](lib/data/local/local_database.dart).

## Requirements

- Flutter 3.47.x / Dart 3.13.x (or a compatible newer stable SDK)
- Android SDK and JDK 17 for Android builds

## Run locally

```bash
flutter pub get
flutter run
```

Shelf starts directly in local mode. No account configuration is needed.
Google Books search requires an API key with the Books API enabled. Without one,
Google may reject requests because unauthenticated quota is unavailable. Set
the key locally when running the app:

```bash
flutter run --dart-define=GOOGLE_BOOKS_API_KEY=your-key
```

Restrict the key to the Google Books API and the app's Android package/signing
certificate where possible. Do not commit the key or place it in source control.
A failed search does not affect already saved books.

## Data and privacy

Reader data is stored in the app's local SQLite database. Shelf does not
currently provide accounts, cloud storage, synchronization, or automated
off-device backups. Exported JSON backups are plaintext and contain personal
reading data; store them accordingly.

Google Books search sends the search query to Google when used. It is separate
from Shelf's local storage: adding a result saves a local copy of its metadata.
The app does not require Google sign-in.

## Test and analyze

The default test suite is hermetic and does not require internet access:

```bash
flutter analyze
flutter test
```

Live Google Books contract tests are tagged `network` and skipped by default.
They can be run deliberately with:

```bash
flutter test --run-skipped --dart-define=GOOGLE_BOOKS_API_KEY=your-key \
  test/google_books_live_test.dart
```

For responsive UI coverage:

```bash
flutter test test/narrow_layout_sweep_test.dart
```

## Android release builds

Release builds require signing credentials supplied through the ignored
`android/key.properties` file (see `android/key.properties.example`) or the
documented `SHELF_KEYSTORE_*` environment variables. Never commit signing keys.

```bash
flutter build apk --release
```

## Current gaps

- No automated cloud backup or cross-device sync; the reader must export
  backups manually.
- SQLite is not encrypted by the app. Device-level protections apply, but
  exported backups are plaintext.
- Book discovery requires network access and uses Google Books.
- No screenshot/golden tests currently pin the approved visual design.
- This repository has no CI workflow or declared project license.
- Run `flutter analyze` and `flutter test` before treating a build as verified.
