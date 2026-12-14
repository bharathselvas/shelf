<div align="center">

<img src="docs/screenshots/icon.png" width="96" alt="Shelf app icon">

# Shelf

**A private reading tracker that lives entirely on your phone.**

No account. No cloud. No ads. Your library stays with you.

[![Latest release](https://img.shields.io/github/v/release/bharathselvas/shelf?label=download&color=5856d6)](https://github.com/bharathselvas/shelf/releases/latest)
[![Quality](https://github.com/bharathselvas/shelf/actions/workflows/quality.yml/badge.svg)](https://github.com/bharathselvas/shelf/actions/workflows/quality.yml)
![Platform](https://img.shields.io/badge/platform-Android%207.0%2B-3ddc84)
![Flutter](https://img.shields.io/badge/Flutter-3.47-02569B)

</div>

<p align="center">
  <img src="docs/screenshots/home_light.png" width="19%" alt="Home: daily goal, streak and the book being read">
  <img src="docs/screenshots/shelf_light.png" width="19%" alt="Shelf: the library as a grid of covers">
  <img src="docs/screenshots/book_detail_light.png" width="19%" alt="Book page: progress and reading session">
  <img src="docs/screenshots/analytics_light.png" width="19%" alt="Analytics: reading time and totals">
  <img src="docs/screenshots/profile_dark.png" width="19%" alt="Profile in dark mode: yearly activity heatmap">
</p>
<p align="center"><sub>Screenshots use sample data.</sub></p>

## Contents

- [Install](#install)
- [Features](#features)
- [Google Books API key](#google-books-api-key)
- [Privacy](#privacy)
- [Build from source](#build-from-source)
- [Architecture](#architecture)
- [Releasing](#releasing)
- [Limitations](#limitations)
- [License](#license)

## Install

1. Download **`shelf.apk`** from the
   [latest release](https://github.com/bharathselvas/shelf/releases/latest).
2. Open it on your phone (Android 7.0 or newer). When Android asks, allow your
   browser or file manager to install apps.

That is the only manual install. Shelf checks for new releases once a day and
shows an **Update** banner; you can also check in **Settings**. Android always
asks you to confirm before anything is installed, and your library is kept.

## Features

### Your library
- Three shelves: **Want to Read**, **Reading** and **Finished**.
- Add books from Google Books search, or by hand with no connection.
- Pick genres or create your own.
- Mark any book as finished, including one you read elsewhere.
- Record where each book came from, what it cost and when you got it.

### Reading
- A timer for **reading sessions**, or log pages manually. Sessions can be
  edited or deleted.
- A daily minutes goal and yearly reading goals.
- Streaks and a yearly activity heatmap.

### Looking back
- Reading time and pages by week, month, year or all time.
- An estimate of when you will finish the book you are reading.
- Plain-language findings: when you read most and whether you are speeding up.
- Personal records, genre mix and spending.

### Notes and quotes
- Notes, bookmarks, quotes and ratings for each book.
- Quote cards you can save to the gallery or share.

### Around the phone
- Home-screen widgets for reading progress and a quote of the day.
- iOS-style design with light and dark themes and large-text support.
- Export and restore the whole library as a JSON file.

> Genres, "mark as finished" for unread books and the new insights are in the
> source and arrive with the release after 1.2.0.

## Google Books API key

Shelf ships **without** a key. Everything works without one except searching
Google Books, for which you use your own free key:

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

The key stays on your device, is sent only to Google, and is left out of
backups.

## Privacy

Your library, sessions and notes are stored in a SQLite database on your phone.
There are no analytics, ads, accounts or sync. Android cloud backup is turned
off for the app.

Shelf uses the network only for:

| When | Who | What is sent |
| --- | --- | --- |
| You search for a book | Google Books | Your search words and your API key |
| A cover is shown for the first time | The cover's image host | A request for that image |
| Once a day, or when you ask | GitHub | A request for the latest release file |

The install permission is used only to hand a downloaded update to Android's
installer.

**Backups are plain text.** An exported file contains your reading data, so
store it somewhere you trust.

## Build from source

You need Flutter 3.47 (Dart 3.13), the Android SDK and JDK 17.

```bash
git clone https://github.com/bharathselvas/shelf.git
cd shelf
flutter pub get
flutter run
```

Debug builds install as a separate app (`app.shelf.reader.phase2qa`), so they
never touch your real library.

```bash
flutter analyze
flutter test                                        # offline and hermetic
flutter test --run-skipped --tags golden test/goldens   # screen snapshots
```

Live Google Books tests are skipped by default:

```bash
flutter test --run-skipped --dart-define=GOOGLE_BOOKS_API_KEY=your-key \
  test/google_books_live_test.dart
```

## Architecture

```text
features/**/presentation      screens and widgets
          ↓
app/state                     ShelfState (ChangeNotifier)
          ↓
domain                        pure Dart models and repository contracts
          ↑
data/local · data/google_books
```

- `lib/main.dart` wires everything together.
- `lib/domain/` has no Flutter imports.
- `lib/core/` holds the theme, shared widgets and the in-app updater.
- The database is at schema version 6
  ([docs/database-schema.md](docs/database-schema.md)). Backups are written as
  version 5, and versions 1 to 5 can be restored.
- No state management package and no UI kit.

## Releasing

Pushing code updates nobody. Publishing a GitHub release does:

1. Raise `version:` in `pubspec.yaml`, for example `1.2.1+3`. The number after
   `+` must go up.
2. `flutter build apk --release`
3. `tool/release.sh "What changed"`

The script refuses to publish an APK signed with a different key, a build number
that did not rise, a version already released, or a build containing a Google
Books key.

Release signing comes from the ignored `android/key.properties` (see
`android/key.properties.example`) or the `SHELF_KEYSTORE_*` environment
variables.

**Back up your keystore.** Every update must be signed with the same key. If it
is lost, people can only move to a new build by uninstalling, which deletes
their library. To release your own fork, set `SHELF_EXPECTED_CERT` to your
certificate's SHA-256 and `SHELF_RELEASES_REPO` to your repository, and change
the update address in `lib/core/update/update_service.dart`.

## Limitations

- No cloud backup or sync between devices; export a backup yourself.
- The database is not encrypted by the app.
- No iOS releases. iOS cannot install updates from inside an app.
- Book search needs a connection and your own API key.

## License

No license has been chosen yet, so all rights are reserved by the author.

The bundled [Inter](https://github.com/rsms/inter) font is under the
[SIL Open Font License 1.1](assets/fonts/OFL.txt).
