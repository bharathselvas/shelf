<a id="top"></a>
<div align="center">

<img src="docs/screenshots/icon.png" width="112" alt="Shelf app icon">

# Shelf

### A private reading tracker that lives entirely on your phone.

Track books, time your reading, keep your streak and save the quotes you love.<br>
**No account. No cloud. No ads.** Your library stays with you.

<br>

<a href="https://github.com/bharathselvas/shelf/releases/latest/download/shelf.apk"><img src="https://img.shields.io/badge/%E2%AC%87%EF%B8%8E_Download_APK-Android_7.0%2B-3ddc84?style=for-the-badge&logo=android&logoColor=white" alt="Download the Shelf APK" height="48"></a>

<sub>Direct download of the latest version · <a href="https://github.com/bharathselvas/shelf/releases/latest">release notes</a> · <a href="#get-the-app">install steps</a></sub>

<br>

[![Latest release](https://img.shields.io/github/v/release/bharathselvas/shelf?label=release&color=5856d6)](https://github.com/bharathselvas/shelf/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/bharathselvas/shelf/shelf.apk?displayAssetName=false&label=downloads&color=5856d6)](https://github.com/bharathselvas/shelf/releases)
[![Quality](https://github.com/bharathselvas/shelf/actions/workflows/quality.yml/badge.svg)](https://github.com/bharathselvas/shelf/actions/workflows/quality.yml)
[![License: GPL v3](https://img.shields.io/badge/license-GPL--3.0-blue)](LICENSE)
![Platform](https://img.shields.io/badge/platform-Android%207.0%2B-3ddc84)
![Flutter](https://img.shields.io/badge/Flutter-3.47-02569B)
[![PRs welcome](https://img.shields.io/badge/PRs-welcome-brightgreen)](CONTRIBUTING.md)

</div>

<br>

<table align="center">
  <tr>
    <td align="center" width="20%"><img src="docs/screenshots/home_light.png" alt="Home: daily goal, streak and the book being read"><br><sub><b>Home</b><br>Goal, streak, current book</sub></td>
    <td align="center" width="20%"><img src="docs/screenshots/shelf_light.png" alt="Shelf: the library as a grid of covers"><br><sub><b>Shelf</b><br>Your library as covers</sub></td>
    <td align="center" width="20%"><img src="docs/screenshots/book_detail_light.png" alt="Book page: progress and reading session"><br><sub><b>Book page</b><br>Progress and sessions</sub></td>
    <td align="center" width="20%"><img src="docs/screenshots/analytics_light.png" alt="Analytics: reading time and totals"><br><sub><b>Analytics</b><br>Time, pages, totals</sub></td>
    <td align="center" width="20%"><img src="docs/screenshots/profile_dark.png" alt="Profile in dark mode: yearly activity heatmap"><br><sub><b>Profile</b><br>Dark mode and heatmap</sub></td>
  </tr>
</table>
<p align="center"><sub>Screenshots use sample data.</sub></p>

**Jump to:** [Get the app](#get-the-app) · [First steps](#first-steps) ·
[Features](#features) · [Book search](#set-up-book-search) ·
[Privacy](#your-privacy) · [FAQ](#faq) · [Roadmap](#roadmap) ·
[Contributing](#contributing) · [For developers](#for-developers)

## Why Shelf?

Most reading apps want an account, keep your library on their servers and
show you ads. Shelf does the opposite.

| | **Shelf** | Typical reading app |
| --- | :---: | :---: |
| Needs an account | No | Usually |
| Library stored | On your phone | On a server |
| Works offline | Yes | Partly |
| Ads or analytics | None | Common |
| Price | Free | Free with ads, or paid |
| Source code | Open (GPL-3.0) | Closed |
| Export all your data | Yes (JSON) | Rarely |

<sub>The right-hand column describes common patterns, not any one app.</sub>

## Get the app

<p>
  <a href="https://github.com/bharathselvas/shelf/releases/latest/download/shelf.apk"><b>⬇︎ Download shelf.apk</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/bharathselvas/shelf/releases/latest">All releases</a>
</p>

1. On your Android phone, tap **Download shelf.apk** above.
2. Open the downloaded file.
3. If Android says it cannot install from this source, tap **Settings**, turn
   on **Allow from this source**, then go back.
4. Tap **Install**.

Works on Android 7.0 and newer. You only do this once: later versions arrive
inside the app. An F-Droid listing is in progress (see the [roadmap](#roadmap)).

<details>
<summary><b>Check the download is genuine (optional)</b></summary>

Each release page shows a SHA-256 checksum next to `shelf.apk`. On a computer:

```bash
sha256sum shelf.apk      # macOS: shasum -a 256 shelf.apk
```

The result must match the checksum on the release page. Every release is signed
with the same key, so Android will only accept real updates over your install.
</details>

## First steps

1. **Add a book.** Open **Shelf** and tap **+**. Search for it online to get its
   cover and details, or type it in yourself.
2. **Start reading.** Open the book and tap **Start Reading Session**.
3. **Set a daily goal.** Go to **Profile → Settings → Daily reading goal**.
4. **Keep what you like.** Save quotes and notes from the book's page.

## Features

<table>
  <tr>
    <td width="50%" valign="top">

**📚 Your library**
- Three shelves: **Want to Read**, **Reading**, **Finished**
- Search for books online with no account or key, or add them by hand offline
- Pick genres or create your own
- Mark any book as finished, even one you read elsewhere
- Note where each book came from, what it cost and when you got it

  </td>
    <td width="50%" valign="top">

**⏱ Reading**
- A timer for **reading sessions**, or log pages by hand
- Edit or delete sessions at any time
- A daily minutes goal and yearly reading goals
- Streaks and a yearly activity heatmap

  </td>
  </tr>
  <tr>
    <td valign="top">

**📈 Looking back**
- Reading time and pages by week, month, year or all time
- An estimate of when you will finish your current book
- Plain-language findings: when you read most, whether you are speeding up
- Personal records, genre mix and spending

  </td>
    <td valign="top">

**✍️ Notes and quotes**
- Notes, bookmarks, quotes and ratings for every book
- Search your saved quotes by words, book or author
- Quote cards you can save to the gallery or share
- A quote-of-the-day widget

  </td>
  </tr>
  <tr>
    <td valign="top">

**📱 Around the phone**
- Home-screen widgets for progress and quotes
- iOS-style design with light and dark themes
- Large-text support: nothing clips at 200%
- In-app updates

  </td>
    <td valign="top">

**🔒 Your data**
- Stored in SQLite on your phone, nowhere else
- Export and restore everything as one JSON file
- Android cloud backup is turned off for the app
- No analytics, ads, accounts or sync

  </td>
  </tr>
</table>

## Set up book search

There is nothing to set up. Search uses [Open Library](https://openlibrary.org),
a free public book database, and you can always add books by hand.

If you prefer Google Books, you can add your own free key:
[step-by-step guide](docs/google-books-key.md). The key stays on your phone and is
not included in your backups.

## Your privacy

Your library, sessions and notes are stored in a SQLite database on your phone.
There are no analytics, ads, accounts or sync. Android cloud backup is turned
off for the app.

Shelf uses the network only for:

| When | Who | What is sent |
| --- | --- | --- |
| You search for a book | Open Library | Your search words |
| You search after adding your own Google key | Google Books | Your search words and your API key |
| A cover is shown for the first time | The cover's image host | A request for that image |
| Once a day, or when you ask | GitHub | A request for the latest release file |

**Permissions:** `INTERNET` for the three things above, and
`REQUEST_INSTALL_PACKAGES` only to hand a downloaded update to Android's
installer (Android still asks you to confirm). On Android 9 and older, storage
write access is used for saving quote cards.

**Backups are plain text.** An exported file contains your reading data, so
store it somewhere you trust.

Because the code is open, you do not have to take this on trust: read it.

## FAQ

<details>
<summary><b>Is it really free?</b></summary>

Yes. Shelf is free software under the GPL-3.0 license: no price, no ads, no
paid tier.
</details>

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
<summary><b>Book search can't find my book, or my Google key doesn't work.</b></summary>

Try the ISBN from the back cover, or add the book by hand. You can also search
Google Books with your own free key. The [key guide](docs/google-books-key.md)
explains how, and what each error means.
</details>

<details>
<summary><b>Will the F-Droid version update my GitHub install?</b></summary>

No. F-Droid signs its builds with its own key, and Android will not install an
app over a copy signed with a different key. To switch between the two, export
a backup first, uninstall, install the other one and import the backup. The
F-Droid build has no in-app updater: F-Droid delivers its updates.
</details>

<details>
<summary><b>Why isn't it on the Play Store?</b></summary>

It is not published there yet. For now you install the APK from GitHub, and the
app updates itself from the same place.
</details>

<details>
<summary><b>Is there an iPhone version?</b></summary>

Not as a download. The code builds for iOS, but no iOS releases are published.
</details>

<details>
<summary><b>Can I translate it?</b></summary>

Shelf is English only today. If you would like to help with another language,
[start a discussion](https://github.com/bharathselvas/shelf/discussions).
</details>

## Roadmap

Nothing here has a date. Pick one up if you like.

- [ ] An [F-Droid](https://f-droid.org/) listing (submission in progress; the
  metadata is in [`fastlane/`](fastlane/metadata/android/en-US))
- [ ] Translations
- [ ] Published iOS builds
- [ ] Shelf's horizontal status row still clips at 200% text on some screens

See the [open issues](https://github.com/bharathselvas/shelf/issues) and
[discussions](https://github.com/bharathselvas/shelf/discussions) for more.

## Contributing

Contributions of every size are welcome: bug reports, fixes, tests, docs and
ideas.

- Start with [CONTRIBUTING.md](CONTRIBUTING.md).
- Look for [`good first issue`](https://github.com/bharathselvas/shelf/labels/good%20first%20issue).
- Ask questions in [Discussions](https://github.com/bharathselvas/shelf/discussions).
- Please follow the [Code of Conduct](CODE_OF_CONDUCT.md).
- Found a vulnerability? See [SECURITY.md](SECURITY.md).

If Shelf helps you read more, a ⭐ on the repo helps other readers find it.

## For developers

<details>
<summary><b>Build, test, architecture and releasing</b></summary>

### Stack

| Part | Choice |
| --- | --- |
| App | Flutter 3.47 (Dart 3.13) |
| Storage | SQLite via `sqlite3` |
| Charts | `fl_chart` |
| Book search | Open Library, or Google Books with your own key |
| State | `ChangeNotifier`: no state-management package, no UI kit |
| Font | [Inter](https://github.com/rsms/inter), bundled |

### Build from source

You need Flutter 3.47, the Android SDK and JDK 17.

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
data/local · data/open_library · data/google_books
```

- `lib/main.dart` wires everything together.
- `lib/domain/` has no Flutter imports.
- `lib/core/` holds the theme, shared widgets and the in-app updater.
- The database is at schema version 6
  ([docs/database-schema.md](docs/database-schema.md)). Backups are written as
  version 5, and versions 1 to 5 can be restored.
- Design conventions: [docs/design/shelf-design-system.md](docs/design/shelf-design-system.md).

### Releasing (maintainers)

Pushing code updates nobody. Publishing a GitHub release does:

1. Raise `version:` in `pubspec.yaml`, for example `1.2.1+3`. The number after
   `+` must go up.
2. `flutter build apk --release`
3. `tool/build_fdroid.sh` makes `shelf-fdroid.apk`, the updater-free copy
   F-Droid checks its own build against (needs podman; see
   [docs/fdroid/SUBMITTING.md](docs/fdroid/SUBMITTING.md)).
4. `tool/release.sh "What changed"`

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

## Acknowledgements

- [Flutter](https://flutter.dev/) and the packages in
  [`pubspec.yaml`](pubspec.yaml)
- [Open Library](https://openlibrary.org) and the
  [Google Books API](https://developers.google.com/books) for book search
- [Inter](https://github.com/rsms/inter) by Rasmus Andersson

## License

Copyright © 2026 bharathselvas.

Shelf is free software under the [GNU General Public License v3.0](LICENSE).
You may use, study, change and share it. If you distribute a changed version,
you must publish its source under the same license. It comes with no warranty.

The bundled Inter font is under the
[SIL Open Font License 1.1](assets/fonts/OFL.txt).

<p align="right"><a href="#top">↑ Back to top</a></p>
