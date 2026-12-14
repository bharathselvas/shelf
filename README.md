# Shelf

Shelf is an Android-first, local-first reading tracker built with Flutter. It
helps readers manage a personal library, record reading sessions, and review
their reading habits.

## Install

Download `shelf.apk` from the
[latest release](https://github.com/bharathselvas/shelf/releases/latest) and
open it on an Android phone (Android 7.0 or newer). Allow your browser or file
manager to install apps when Android asks. Later versions arrive inside the app.

## What's new in 1.2

- **iOS-style design** throughout: large titles, grouped lists, segmented
  controls and a tab bar that keeps each tab's place.
- **Home-screen widgets** for reading progress and a quote of the day.
- **Quote share cards** that you can save to the gallery or send.
- **In-app updates** from GitHub Releases.
- **Bring your own key** for Google Books search. No key ships with the app.
- Add a book by hand, edit reading sessions and set daily reading goals.

## What it does

- Stores books, shelf status, progress, profile, preferences, reading sessions,
  goals, notes, bookmarks, quotes, and reviews in SQLite on the device.
- Lets you pick or create genres and mark any book as finished.
- Shows reading analytics, finish-date estimates, streaks and a yearly activity
  heatmap.
- Supports export and restore through a versioned JSON backup.
- Uses Google Books for optional book discovery, with your own API key. This is
  public book search, not Google sign-in. Saved reader data works offline.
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

The SQLite schema is at version 6. See [docs/database-schema.md](docs/database-schema.md)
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

## Google Books API key (bring your own)

Saving, tracking and adding books by hand need no key. Searching Google Books
does: each reader uses their own free key.

1. In [Google Cloud Console](https://console.cloud.google.com/), create or pick
   a project.
2. Enable the
   [Books API](https://console.cloud.google.com/apis/library/books.googleapis.com).
3. Open **Credentials**, then **Create API key**.
4. Restrict the key to the Books API. Do **not** add an Android app restriction:
   Shelf's requests do not carry the headers it checks, so Google would refuse
   them.
5. In Shelf, tap **Add your Google Books API key** on the search screen, or open
   **Profile → Settings → Book search**. Paste the key and tap **Save**.

The key is stored only on your device, is sent only to Google, and is not
included in library backups.

## Data and privacy

Reader data is stored in the app's local SQLite database. Shelf does not
currently provide accounts, cloud storage, synchronization, or automated
off-device backups. Exported JSON backups are plaintext and contain personal
reading data; store them accordingly.

Google Books search sends the search query to Google when used. It is separate
from Shelf's local storage: adding a result saves a local copy of its metadata.
The app does not require Google sign-in.

Installed release builds also ask GitHub once a day whether a newer version
exists. Nothing about you or your library is sent.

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

## Publishing an update

Installed Android release builds read `latest.json` from the latest GitHub
release once a day, and offer a newer version in a banner and in
**Settings → Check for updates**. Android asks the reader to confirm each
install. Pushing code alone updates nobody; publishing a release does:

```bash
# 1. raise `version:` in pubspec.yaml, e.g. 1.2.1+3 (the number after + must rise)
flutter build apk --release
tool/release.sh "What changed"
```

The script refuses a different signing key, a build number that did not go up, a
version already published, and an APK containing a Google Books key.

## Android release builds

Release builds require signing credentials supplied through the ignored
`android/key.properties` file (see `android/key.properties.example`) or the
documented `SHELF_KEYSTORE_*` environment variables. Never commit signing keys.

**Back up the release keystore.** Every update must be signed with the same key;
if it is lost, installed copies can only be replaced by uninstalling, which
deletes the library on that phone. If you build your own releases, set
`SHELF_EXPECTED_CERT` to your certificate's SHA-256.

## Current gaps

- No automated cloud backup or cross-device sync; the reader must export
  backups manually.
- SQLite is not encrypted by the app. Device-level protections apply, but
  exported backups are plaintext.
- Book discovery requires network access and uses Google Books.
- iOS builds are not published, and iOS cannot self-update.
- No project license is declared.
- Run `flutter analyze` and `flutter test` before treating a build as verified.
