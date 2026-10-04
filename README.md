# Shelf

A personal reading tracker. Track what you're reading, log progress, and see
reading statistics over time.

> **Status:** UI-first reconstruction from a Figma design. All data is currently
> **mock/static** — there is no backend, no authentication, and no network data
> source. Book covers load from remote URLs.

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
│   └── state/shelf_state.dart      ChangeNotifier app state (repos in, UI out)
├── core/
│   ├── theme/                    colors, text styles, font family, ThemeData
│   └── constants/app_spacing.dart
├── domain/                       Pure Dart — no Flutter imports
│   ├── models/                   Book, ShelfBook, ReadingStatus, UserProfile
│   └── repositories/             Book/Shelf/Profile contracts
├── data/mock/                    In-memory contracts (stand-in backend)
│   ├── mock_catalogue.dart       Static 8-book catalogue
│   └── mock_*_repository.dart
├── features/<feature>/presentation/
│   └── screens/ · widgets/       UI only — never imports data/
└── (deleted: lib/mock, lib/prototype — migrated, not duplicated)
```

Navigation is an `IndexedStack` of four tabs (Home, Shelf, Analytics, Profile)
plus `MaterialPageRoute` pushes to Book Detail and Settings, and a modal bottom
sheet for search.

**Dependency direction:** `features → app → domain ← data/mock`, with
`main.dart` wiring the current in-memory backend. The UI depends only on
repository contracts; swapping in Supabase/Google Books later means new
`data/` implementations, not UI rewrites. There is no state-management
framework, no DI framework, and no persistence yet — data is in-memory and
async-shaped (`Future`-based contracts) so backends can slot in.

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

---

## License

Inter font files in `assets/fonts/` are licensed under the SIL Open Font
License 1.1 — see `assets/fonts/OFL.txt`.