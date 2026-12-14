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

## What is Shelf?

Shelf helps you keep track of what you read. Add your books, start a timer when
you sit down to read, and watch your streak and progress build up. It works
offline, needs no sign-up, and nobody but you can see your library.

**Quick links:** [Get the app](#get-the-app) ·
[First steps](#first-steps) · [Features](#features) ·
[Set up book search](#set-up-book-search) · [Questions](#questions) ·
[Your privacy](#your-privacy) · [For developers](#for-developers)

## Get the app

1. On your Android phone, open the
   [latest release](https://github.com/bharathselvas/shelf/releases/latest) and
   tap **`shelf.apk`** to download it.
2. Open the downloaded file.
3. If Android says it cannot install from this source, tap **Settings**, turn
   on **Allow from this source**, then go back.
4. Tap **Install**.

Works on Android 7.0 and newer. You only do this once: later versions arrive
inside the app.

## First steps

1. **Add a book.** Open **Shelf** and tap **+**. Type the title in yourself, or
   [set up book search](#set-up-book-search) to find it with its cover.
2. **Start reading.** Open the book and tap **Start Reading Session**.
3. **Set a daily goal.** Go to **Profile → Settings → Daily reading goal**.
4. **Keep what you like.** Save quotes and notes from the book's page.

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

## Set up book search

Searching for books uses Google Books, which needs a free key of your own.
Shelf does not ship with one. It takes about five minutes, once.

1. Open [Google Cloud Console](https://console.cloud.google.com/) and create a
   project (any name).
2. Turn on the
   [Books API](https://console.cloud.google.com/apis/library/books.googleapis.com).
3. Go to **Credentials → Create credentials → API key** and copy the key.
4. Edit the key and restrict it to the **Books API**. Leave the application
   restriction set to **None**, or Google will refuse Shelf's searches.
5. In Shelf, tap **Add your Google Books API key** on the search screen (or
   **Profile → Settings → Book search**), paste it, and tap **Save**.

The key stays on your phone and is not included in your backups.

## Questions

<details>
<summary><b>How do updates work?</b></summary>

Shelf checks once a day when you open it. If there is a new version, an
**Update** banner appears. You can also go to
**Profile → Settings → Check for updates**. Android asks you to confirm, and
your library stays as it is.
</details>

<details>
<summary><b>How do I move my library to a new phone?</b></summary>

Export it from **Settings**, copy the file to the new phone, install Shelf there
and import the file. Do this now and then anyway: Shelf has no cloud backup.
</details>

<details>
<summary><b>Will I lose my books if I uninstall?</b></summary>

Yes. Everything lives on your phone, so export a backup first.
</details>

<details>
<summary><b>Book search says it needs a key, or finds nothing.</b></summary>

Add your key as described in [Set up book search](#set-up-book-search), then use
**Check** next to the key field. If Google refuses it, make sure the Books API
is turned on and the key has no app restriction.
</details>

<details>
<summary><b>Is there an iPhone version?</b></summary>

Not as a download. The code builds for iOS, but no iOS releases are published.
</details>

## Your privacy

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

## For developers

<details>
<summary><b>Build, test, architecture and releasing</b></summary>

### Build from source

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

### Architecture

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

### Releasing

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

</details>

## Found a problem?

[Open an issue](https://github.com/bharathselvas/shelf/issues) and say what you did,
what happened and your Android version. Please leave your API key out.

## License

Copyright © 2026 bharathselvas.

Shelf is free software under the [GNU General Public License v3.0](LICENSE).
You may use, study, change and share it. If you distribute a changed version,
you must publish its source under the same license. It comes with no warranty.

The bundled [Inter](https://github.com/rsms/inter) font is under the
[SIL Open Font License 1.1](assets/fonts/OFL.txt).
