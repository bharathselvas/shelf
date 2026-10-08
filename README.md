# Shelf

A personal reading tracker. Track what you're reading, log progress, and see
reading statistics over time.

> **Status:** Local-first reading tracker with Google Books discovery. The
> default backend is a durable on-device SQLite database — no account, no
> Supabase, no auth. Search uses the real Google Books API; added books are
> fully persisted locally, so saved shelves work offline. The mock backend
> remains available for UI development; the Supabase backend is retained but
> opt-in via `--dart-define=SHELF_BACKEND=supabase` and is never used in the
> normal path.

---

## Development prerequisites

| Requirement | Version used for this baseline | Notes |
| ----------- | ----------------------------- | ----- |
| Flutter SDK | **3.47.6** (stable) | Dart 3.13.5 |
| Android SDK | compileSdk/targetSdk **36** | Android SDK Platform 36 + build-tools |
| JDK | **JDK 17** | Gradle needs a full JDK, not a JRE |
| Android Studio / emulator | optional | For running on a device |

### The Flutter SDK must be on your `PATH`

Every `flutter` command in this project requires `flutter` to resolve from
`PATH`. If `flutter --version` reports "command not found", the SDK is installed
somewhere it isn't reachable from your shell. Point `PATH` at your SDK's
`bin` directory (where the `flutter` executable lives) and reopen the shell.

Verify:

```bash
flutter --version      # must print a version, not "command not found"
flutter doctor -v      # Android toolchain must be [✓]
```

`flutter doctor -v` is the authoritative check for the Android toolchain. If it
reports a JRE without a compiler, point Flutter at a full JDK:

```bash
flutter config --jdk-dir="/absolute/path/to/jdk-17"
```

> **Note:** invoking `android/gradlew` directly bypasses Flutter's JDK selection
> and may fail with *"does not provide the required capabilities: [JAVA_COMPILER]"*
> if the system default `java` is a JRE-only install. Prefer `flutter build ...`,
> or export `JAVA_HOME` to a full JDK first.

### Android SDK location

Gradle locates the Android SDK via `android/local.properties` (`sdk.dir`), which
is generated per-machine and git-ignored. `ANDROID_HOME` is not required.

### Fonts

Inter is **bundled** in the repository under `assets/fonts/` (weights 400/500/600/700),
so the app needs no network access to render type. It is licensed under the
SIL Open Font License 1.1 — see `assets/fonts/OFL.txt`. No font is downloaded at
runtime.

---

## Getting started

```bash
flutter pub get
flutter analyze
flutter test
flutter run                  # debug, on a connected device or emulator
flutter build apk --debug
```

---

## Supabase setup

| Area | Status |
| ---- | ------ |
| Supabase infrastructure / client init | READY |
| Database schema | READY (migrations written, not applied) |
| RLS policies | READY (migrations written, not applied) |
| Real (Supabase) repositories | READY |
| Authentication | NOT IMPLEMENTED (Phase 3.4) |

The composition root picks the backend once, at startup:

```text
Supabase configured  -> Supabase repositories (books, shelf, profile)
Supabase absent      -> in-memory mock repositories
```

No screen or widget ever asks which backend is active. Unconfigured builds,
local UI work and tests all keep using the mocks — you never need a Supabase
project to launch the app.

**With Supabase configured, sign-in is required.** The `books` catalogue is
world-readable, but `user_books` and `profiles` are protected by RLS and are
only reachable for an authenticated session. Until Phase 3.4 adds
authentication, a configured app reports that it has no reader and stops
rather than inventing an identity or silently falling back to mock data.

1. Create a project at [Supabase](https://supabase.com/dashboard) (or reuse one).
2. Open **Project Settings → Data API**: copy the **Project URL** and the
   **public publishable key** (`sb_publishable_…`; legacy `anon` key also
   accepted via `SUPABASE_ANON_KEY`). Never use the `service_role` key.
3. Provide them locally — pick one:
   ```bash
   cp dart-define.example.json dart-define.json
   # edit dart-define.json with the real values, then:
   flutter run --dart-define-from-file=dart-define.json
   ```
   or pass flags directly:
   ```bash
   flutter run \
     --dart-define=SUPABASE_URL=https://your-project.supabase.co \
     --dart-define=SUPABASE_PUBLISHABLE_KEY=your-public-publishable-key
   ```
4. Never commit real credentials: `dart-define.json`, `.env` and `.env.*`
   are gitignored. Only `dart-define.example.json` (placeholders) is tracked.
5. **NEVER** put `service_role`, database passwords, or JWT secrets in the
   Flutter app — the public publishable key is the only key this client may
   hold. The client runs as an ordinary user; the Phase 3.2 RLS policies, not
   key secrecy, are what protect data.

Without configuration the app prints a notice and keeps running on mocks;
malformed configuration fails fast with a field-naming (value-free) error.

---

## Release signing

Release credentials are **never committed**. They are read from outside the
build, in one of two ways:

**1. `android/key.properties`** (git-ignored)

```bash
cp android/key.properties.example android/key.properties
# then fill in the four values
```

**2. Environment variables** (preferred in CI)

| Variable | Purpose |
| -------- | ------- |
| `SHELF_KEYSTORE_STORE_FILE` | Absolute path to the `.jks` |
| `SHELF_KEYSTORE_STORE_PASSWORD` | Keystore password |
| `SHELF_KEYSTORE_KEY_ALIAS` | Key alias |
| `SHELF_KEYSTORE_KEY_PASSWORD` | Key password |

`assembleRelease` / `bundleRelease` **fail with an explicit error** if these are
missing or incomplete. The build never silently falls back to the debug signing
key. `android/.gitignore` already excludes `key.properties`, `*.jks` and
`*.keystore`.

Generate a keystore with:

```bash
keytool -genkey -v -keystore ~/keys/shelf-release.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias shelf
```

Keep the resulting file outside the repository.

---

## Application identity

| Platform | Identifier |
| -------- | ---------- |
| Android `applicationId` / namespace | `app.shelf.reader` |
| Android source package | `app.shelf.reader` |
| iOS `PRODUCT_BUNDLE_IDENTIFIER` | `app.shelf.reader` |
| iOS test bundle | `app.shelf.reader.RunnerTests` |

> **`app.shelf.reader` is a provisional project identifier, not a claim of
> ownership over any real domain.** No production domain is recorded in this
> repository, so a neutral identifier was chosen deliberately rather than
> inventing one. Confirm or replace it with the project's final store identity
> **before distribution** — an app identifier cannot be changed after a store
> listing is live.
>
> To change it, update: `android/app/build.gradle.kts` (`namespace`,
> `applicationId`), the Kotlin package declaration in
> `android/app/src/main/kotlin/<path>/MainActivity.kt` (and its directory), and
> `PRODUCT_BUNDLE_IDENTIFIER` in `ios/Runner.xcodeproj/project.pbxproj`.

The app is **portrait-only**, declared consistently in
`ios/Runner/Info.plist` and locked at runtime in `lib/main.dart`.

`INTERNET` permission is declared once in
`android/app/src/main/AndroidManifest.xml` and inherited by every build variant.
It is required because book covers load from remote URLs.

---

## Current architecture

```text
lib/
├── main.dart                     Composition root + tab shell + bottom nav
├── app/
│   ├── reading_status_label.dart   Status -> display string (presentation)
│   └── state/
│       ├── shelf_state.dart           ChangeNotifier app state (repos in, UI out)
│       └── active_reading_session.dart  The one open session, if any
├── core/
│   ├── theme/                    colors, text styles, font family, ThemeData
│   └── constants/app_spacing.dart
├── domain/                       Pure Dart — no Flutter imports
│   ├── models/                   Book, ShelfBook, ReadingStatus, UserProfile,
│   │                             ReadingSession
│   └── repositories/             Book/Shelf/Profile/ReadingSession contracts
├── data/
│   ├── mock/                       In-memory backend (never removed)
│   │   ├── mock_catalogue.dart     Static 8-book catalogue
│   │   └── mock_*_repository.dart
│   ├── local/                     SQLite backend (the default, durable)
│   │   ├── local_database.dart        schema, PRAGMA user_version, open/close
│   │   └── local_*_repository.dart    Book/Shelf/Profile/Settings/ReadingSession
│   ├── google_books/            Real Volumes API discovery metadata
│   │   └── google_books_book_repository.dart
│   ├── transfer/                  Versioned JSON export/import
│   │   └── shelf_transfer_service.dart
│   └── supabase/                  Supabase backend (opt-in, Phase 3.3)
├── features/<feature>/presentation/
│   └── screens/ · widgets/       UI only — never imports data/
└── (deleted: lib/mock, lib/prototype — migrated, not duplicated)
```

Navigation is an `IndexedStack` of four tabs (Home, Shelf, Analytics, Profile)
plus `MaterialPageRoute` pushes to Book Detail, Reading History and Settings,
and a modal bottom sheet for search.

### Reading sessions and reading history

A reading session is a real period of reading one book, recorded as
`book_id`, `started_at`, `ended_at`, `start_page`, `end_page`.
`pages_read` and `duration` are **derived** in the domain
(`lib/domain/models/reading_session.dart`) and never stored, so a recorded
session cannot drift away from its own page range.

* **Start / end.** "Start Reading Session" appears on Home and Book Detail for
  a book that is on the shelf and not finished. Starting records
  `start_page = current_page` and does **not** reset progress; a
  WANT_TO_READ book goes through the existing `startReading` transition. There
  is no new reading status. "End Session" persists the session exactly once.
* **One at a time.** V1 allows a single open session. A second start is refused
  and names the book still being read; the open session is never silently
  overwritten or terminated. The open marker is in-memory only, so a
  force-kill cannot leave a phantom session behind.
* **Progress is not history.** Changing `current_page` — via the page stepper
  or "Log Progress" — updates progress and nothing else. It never fabricates a
  session.
* **Finishing closes the session.** `finish()` closes any session open for
  that book in the same action, recording the page the reader had reached, so
  history gets exactly one row and no duplicates.
* **History is derived, never duplicated.** Reading History (Profile →
  Preferences → Reading history) and the Book Detail history section read
  persisted sessions straight from SQLite; no session-derived totals are
  written into other tables.
* **Historical.** Once recorded, a session is not recomputed from the book's
  current page — a session of 100 → 125 still reads 100 → 125 / 25 pages after
  the reader has moved on to page 200.
* **Deleting a book** cascades its sessions (`book_id REFERENCES books(id) ON
  DELETE CASCADE`), so history can never outlive the book it describes.
* Timestamps are persisted as fixed-width ISO-8601 **UTC** and converted to the
  reader's local zone for display. There is no background timer,
  notification, or foreground service: a session is a start and an end instant.

Reading speed, streaks, goals, charts and heatmaps are deliberately **not**
implemented — those are later phases.

### Google Books

Search is powered by the Google Books Volumes API (`GET
https://www.googleapis.com/books/v1/volumes`):

* `?q=...&maxResults=20` for search, `GET /volumes/{id}` for a single book.
* Without a key you share a low daily quota with other traffic from the same network — quota exhaustion surfaces as a clean `Google Books request failed (HTTP 429)` message, not a crash. For regular use, create a key in Google Cloud Console and supply it via
  `--dart-define=GOOGLE_BOOKS_API_KEY=...` (empty by default — keyless
  access works for small quotas). Never commit a real key.
* Each result is normalized into the domain `Book`: title, authors, cover,
  synopsis, page count (nullable — never fabricated), categories, publisher,
  published date, language, ISBN-10/13, preview/info links, and retail
  (saleability/list/retail price/buy link) when present. Missing metadata is
  left null/empty and the UI renders it gracefully (cover fallback gradient,
  "No description available.", no price line).
* New user books are persisted fully in SQLite when added to the shelf, so
  the Shelf, Home, Book Details, reading progress, export/import all work
  without any network afterwards.

**What requires network:** searching for new books, and tapping external
preview/info/buy links. **What works offline:** everything else — shelf
CRUD, progress, status transitions, reading sessions, reading history, profile,
settings, analytics, export, import, restarts.

### Backend selection

```
--dart-define=SHELF_BACKEND=local      (default) durable SQLite, no auth
--dart-define=SHELF_BACKEND=mock       in-memory dev backend, no auth
--dart-define=SHELF_BACKEND=supabase   cloud backend behind Google sign-in
```

Supabase is never chosen merely because `SUPABASE_URL`/key values are set;
it is used only when explicitly selected.

### Local-first data layer

`lib/data/local/` opens `shelf.db` (SQLite via `package:sqlite3` +
`sqlite3_flutter_libs`) in the documents directory. Tables: `books`,
`shelf_entries` (status + current page), `profiles` (one row), `settings`
(key/value), and `reading_sessions` (completed sessions, indexed on `book_id`
and `started_at`). Schema versioning via `PRAGMA user_version`;
`shelfSchemaVersion` is 3 — v3 added `reading_sessions` as a purely additive
migration, so no existing table was rebuilt and no user data was reset.
`PRAGMA foreign_keys = ON` is issued on every open (it is per connection, not
stored in the file), which is what makes the `ON DELETE CASCADE` from
`reading_sessions` and `shelf_entries` actually fire. Repositories enforce the
same domain invariants as the mock backend (finished snaps to full pages,
etc.). On desktop Linux the app resolves the system `libsqlite3.so.0`
automatically (see `local_database.dart`).

`LocalBookRepository` searches the local `books` table. In local mode the mock
catalogue remains the source of books you can *add*; it is deliberately kept
separate from persisted user data (no fake books are seeded into the shelf).

### Export / import

`ShelfTransferService` (`lib/data/transfer/`) writes a versioned backup:

```json
{ "format": "shelf", "version": 2, "exportedAt": "…",
  "profile": {…}, "books": […], "shelf": […], "settings": {…} }
```

Exports contain only user data — never tokens, keys, passwords or secrets.
Import pipeline: parse → format/version/field validation → reject unknown
enums, missing fields, dangling book references, duplicates, or page numbers
out of range → normalize via the `ShelfBook` invariants → confirmation
boundary (UI dialog with counts) → a single transaction that fully replaces
existing data. Conflict policy: **replace**, documented, never merge. A failed
import rolls back and leaves the database unchanged. UI lives in
Settings → DATA → Export/Import.

**Dependency direction:** `features → app → domain ← data/{mock,supabase}`,
with `main.dart` choosing between the two backends at startup. The UI depends
only on repository contracts, so adding a backend means new `data/`
implementations, not UI rewrites. `lib/domain/` stays pure Dart — no Flutter
and no Supabase imports, which `test/supabase_architecture_test.dart` enforces.
There is no state-management framework and no DI framework; repository
selection is explicit constructor injection from the composition root.

Supabase specifics:

- The shelf repository scopes every statement by the session's user id and
  relies on the Phase 3.2 RLS policies as the actual guarantee. It never
  accepts a user id from the UI and never uses a privileged key.
- `user_books.page_count` is a per-row snapshot of `books.page_count`, written
  from the same value on every insert and update, so the
  `CHECK (current_page <= page_count)` constraint validates against the book's
  real length. Progress percentage is always derived in the domain and is never
  stored.
- Failures are translated at the repository boundary into one exception type;
  the existing `ShelfState` catch-all reports them via `lastError` /
  `initError`. Expected rejections (duplicate add, book not shelved, unchanged
  value) stay `false`, as the contracts specify.

---

## Known issues

This is a UI-first build; several interactions are decorative. Known gaps:

- Analytics recreates the Figma layout; pace, heatmap, monthly bars, averages
  and streak records are illustrative sample content (no session history is
  tracked yet). Genre mix, length buckets and longest book are real.
- "Log Progress" shows a snackbar and does not persist anything.
- Book Detail cannot change reading status; the overflow menu does nothing.
- Settings (reading goal, appearance) does not affect any other screen.
- Several Settings rows have no handler.
- Search results always show "Added".
- Mock data contains some internal inconsistencies.
- The Supabase repositories have never been run against a real project: no
  project is linked and the Phase 3.2 migrations have not been applied. They
  are verified offline (mapping, error classification, unauthenticated
  behaviour), not end-to-end.
- The `books` catalogue ships empty — there is no seed data, so a real backend
  shows no books until the catalogue is populated.
- Catalogue search matches title and author as case-insensitive substrings, but
  genres only as whole-element containment, because Postgres cannot apply
  `ILIKE` to `text[]`. Searching `fic` will not find the `Fiction` genre.
- `profiles.member_since` is never written (the signup trigger does not set
  it), so Profile renders "Reading since" with no value.

---

## License

Inter font files in `assets/fonts/` are licensed under the SIL Open Font
License 1.1 — see `assets/fonts/OFL.txt`.