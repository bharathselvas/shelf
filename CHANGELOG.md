# Changelog

All notable changes to Shelf are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [1.2.4] - 2026-12-27

### Added
- Book search works straight away, with no key, using Open Library. Add your own
  Google Books key only if you prefer to search there.
- A step-by-step guide to getting a Google Books key, linked from the app.

## [1.2.3] - 2026-12-25

### Changed
- Searching Collected lines finds quotes by author, including the authors of
  your personal quotes, and lists the matching quotes in either view.

## [1.2.2] - 2026-12-15

### Changed
- Preparing for F-Droid: Shelf can now be built without the in-app updater.
  Nothing changes in the app you have.

## [1.2.1] - 2026-12-15

### Added
- Choose from, or create, a book's genres.
- Mark any unfinished book as finished, including one you read elsewhere.
- Insights and Reading habits, with an estimate of when you will finish the
  book you are reading.
- GPL-3.0 license.

### Changed
- A clearer update banner.
- Friendlier README, and SQLite loading now works on Linux distributions other
  than Fedora.

## [1.2.0] - 2026-12-15

### Added
- iOS-style design on every platform, with light and dark themes and
  large-text support.
- Home-screen widgets for reading progress and a quote of the day.
- Quote cards you can save to the gallery or share.
- In-app updates from GitHub releases.
- Book search with your own Google Books API key (no key is built in).

## [1.0.0] - 2026-10

First version: a library with three shelves, reading sessions, goals,
analytics, notes, quotes and bookmarks, and JSON export and import. All data
is stored on the device in SQLite.

[1.2.4]: https://github.com/bharathselvas/shelf/releases/tag/v1.2.4
[1.2.3]: https://github.com/bharathselvas/shelf/releases/tag/v1.2.3
[1.2.2]: https://github.com/bharathselvas/shelf/releases/tag/v1.2.2
[1.2.1]: https://github.com/bharathselvas/shelf/releases/tag/v1.2.1
[1.2.0]: https://github.com/bharathselvas/shelf/releases/tag/v1.2.0
