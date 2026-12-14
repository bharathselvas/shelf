# Shelf production readiness

**Assessment: not production ready.** The current worktree passes its Flutter
test and analysis gates and a debug QA build launches on an Android emulator.
Release signing is unavailable. Live Google Books discovery was verified with
the ignored local `dart-define.json`; a build without that local configuration
shows the expected missing-key error. The OPPO received limited QA; fuller
functional flows were exercised on the isolated Pixel emulator.

## Build and test evidence

Executed in this worktree with Flutter 3.47.6 / Dart 3.13.5:

| Command | Result |
| --- | --- |
| `flutter pub get` | Passed; lockfile resolves `share_plus` 12.0.2 and `file_picker` 10.3.10. |
| `flutter test --reporter compact` | Passed: 658 passed, 1 skipped (network-tagged Google Books coverage). |
| `flutter analyze` | Passed with no findings. |
| `flutter build apk --debug` | Passed; `build/app/outputs/flutter-apk/app-debug.apk`. |
| `flutter build apk --debug --dart-define-from-file=dart-define.json` | Passed with local, git-ignored Google Books configuration; live search returned results. The secret value is not included in this report. |
| `flutter doctor --android-licenses` | Passed after accepting the one pending microXR system-image license; output: `All SDK package licenses accepted`. |
| `flutter build appbundle --release` | Blocked by the intentional release-signing guard. Missing `storeFile`, `storePassword`, `keyAlias`, and `keyPassword`. |

The build emits an upstream compatibility warning that `file_picker` and
`share_plus` use the Kotlin Gradle Plugin and Flutter may require migration in a
future release. It does not currently block builds.

## Emulator and visual QA

Installed and launched `app.shelf.reader.phase2qa` on the Pixel 10 Pro XL AVD
(Android 17 / API 37, 1344 × 2992 px, 480 dpi). The screenshot showed the Shelf UI and
the resumed activity was `app.shelf.reader.phase2qa/app.shelf.reader.MainActivity`.
All QA data is isolated under that QA application ID; the production package
`app.shelf.reader` was not uninstalled or overwritten.

Captured and visually inspected the following root screens in Light and Dark:

- Home
- Shelf
- Quotes
- Analytics
- Profile
- Reading History
- Reading Goals

Settings was inspected in Light and Dark. Reading History and Reading Goals
empty states were captured in both Light and Dark. Light, Dark, and System were changed
through the actual Settings interface. Dark and System appearance were observed
after force-stop/relaunch. With System selected, switching Android night mode
changed the app from dark to light. Settings also shows the existing export and
import actions, reading-goal link, and local-storage disclosure.

Screenshots are in `/tmp/shelf-qa/` for this machine/session. Key files:
`home-light.png`, `shelf-light.png`, `quotes-light.png`,
`analytics-light.png`, `profile-light.png`, and their `*-dark.png` counterparts;
`settings-light.png`, `settings-dark.png`, `settings-system-night.png`,
`system-night-restart.png`, and `system-day.png` record theme behavior.

The emulator library was populated only inside the isolated `.phase2qa`
installation using live Google Books results for Atomic Habits and The Great
Gatsby. Book Details, catalogue search/add, reading status, page progress, and
restart persistence were inspected. Incrementing a book's page did not create a
reading session. A session was started and ended; a bookmark and QA-labeled
quote were saved. The Quotes tab displayed the quote with book/author
attribution; Paper, Night, and Accent share styles were inspected and Android's
native sharesheet preview displayed the generated image (no destination was
selected). Quote editing, reviews, historical session editing, and populated
goal calculations remain unverified. Reading History and Reading Goals were
inspected in their empty states.

The ignored local `dart-define.json` enabled live searches for “Atomic habits”
and “The Great Gatsby F Scott Fitzgerald”; results were saved in the isolated
QA database. On the physical OPPO QA installation, Atomic Habits had no page
count; Book Details was opened at `/tmp/shelf-qa/oppo-book-details.png`.
`add-book.png` records the add/search sheet and keyboard.

The latest configured debug QA APK was installed with `adb install -r` and
launched on the connected OPPO CPH2491 (Android 16 / API 36, 1240 × 2772 px,
560 dpi). Shelf Home was visibly confirmed on the device at
`/tmp/shelf-qa/oppo-shipped-current.png`; prior captures include
`oppo-home-updated.png` and `oppo-book-details.png`. The QA app data was
preserved by updating only `app.shelf.reader.phase2qa`. The production package
`app.shelf.reader` remains installed and was not modified. ADB lists both the
OPPO and Pixel emulator.

At Android 200% font scaling, Home remained readable in the captured state,
but Shelf's horizontal status counters are visibly clipped at the right edge.
The UI is frozen by repository instructions, so this is recorded for approved
follow-up instead of changing layout during this pass.

With Wi-Fi and mobile data disabled, Shelf, Quotes, and Analytics rendered
saved data from SQLite. A forced restart retained the QA library and page
progress. Connectivity was restored afterward. No real-reader data was used or
overwritten. The network-tagged live catalogue test remains skipped by the
hermetic default.

## Data, offline behavior, privacy

The architecture and manifest inspected in this worktree use SQLite for reader
data. The database schema is version 6. Core library, progress, session,
notes, bookmark, quote, review, goals, and settings behavior is exercised by the
automated suite, but restart persistence and import replacement were not
manually exercised against populated device data during this QA pass.

JSON transfer is a plaintext backup containing reader data (including notes,
bookmarks, quotes, and reviews). Treat exported files as private and store/share
them accordingly. Import replaces the library and must only be used after
reviewing its preview and confirmation. No destructive import was run on device.

The Android manifest declares only `android.permission.INTERNET`. Google Books
catalogue requests and remote cover-image loads are the observed external
network use. When a reader searches the catalogue, the search query and
configured Google Books API key are sent to `www.googleapis.com`; remote cover
URLs are fetched to display covers. Saved reader data is held locally in
SQLite; Shelf has no account or sync service in this architecture. Android Auto Backup defaults to enabled and can include app databases, so the
manifest now explicitly disables it and provides legacy plus Android 12+ rules
excluding app files, databases, and preferences from cloud backup and device
transfer (see [Android Auto Backup guidance](https://developer.android.com/identity/data/autobackup)). JSON export
remains an intentional user-directed file/share operation. No analytics or
crash-reporting SDK was found in the inspected dependency/application
configuration. This is a code/configuration inspection, not a legal privacy-
compliance determination.

## Android identity and signing

- Production application ID: `app.shelf.reader` (unchanged).
- QA debug application ID: `app.shelf.reader.phase2qa`.
- Manifest label: `Shelf`.
- Version: `1.0.0+1` from `pubspec.yaml`.
- Release signing is configured to fail closed unless all four credentials are
  supplied in ignored `android/key.properties` or the documented
  `SHELF_KEYSTORE_*` environment variables.
- No `android/key.properties` or keystore file was found in this checkout.
- No production-signed APK/AAB was generated; there is no release checksum.
- QA debug APK: `build/app/outputs/flutter-apk/app-debug.apk`, 205,414,260 bytes,
  SHA-256 `e17af9c71b3f60f2f91b58454f25916d50df784b0b33409a15a9ede652abd541`.
  It identifies as `app.shelf.reader.phase2qa`, version `1.0.0` (code 1),
  min SDK 24, target SDK 36, compile SDK 36, and is debug-signed.

The owner must provide the existing production keystore path and credentials
through the established ignored file or secure CI environment. Do not create a
replacement key. Once supplied, rebuild and verify the certificate against the
existing Play Console identity before distribution.

## Store material inventory

- **Name:** Shelf
- **Short description draft:** A calm, private space to organize books and keep your reading moving.
- **Full description draft:** Shelf is a local-first reading tracker for your personal library. Organize books by reading status, record progress and reading sessions, keep quotes and bookmarks, set reading goals, and review your reading history and analytics. Your library stays on this device. Google Books is used only when you choose to discover a book; internet access is also used to load remote book covers. Export a JSON backup when you want to keep or move a copy of your reading data.
- **Screenshots:** `/tmp/shelf-qa/` contains inspected engineering screenshots, including isolated QA book data. Capture store-ready screenshots using owner-approved content and device dimensions.
- **Icon:** new open-book/S Shelf mark is in `assets/branding/shelf-app-icon.png` and Android launcher density resources; confirm final store artwork at release review.
- **Privacy policy / Play declarations / content rating:** require owner review and distribution-specific legal and console information; none is asserted as complete here.

## Known release blockers

1. Supply and verify the existing production signing credentials.
2. Resolve the confirmed 200% Android font-scale clipping in Shelf's horizontal
   status/filter row within the approved UI direction.
3. Complete remaining populated-data regression for history editing, goals,
   reviews, and JSON import/export. No destructive import was performed.
4. Complete full regression on the physical OPPO handset; launch, Home, and
   Book Details only were inspected there.
5. Owner review of store metadata, privacy policy, data safety declarations,
   content rating, and final store screenshots.

