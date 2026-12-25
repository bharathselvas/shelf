# Contributing to Shelf

Thanks for wanting to help. Shelf is a small, local-first reading tracker, and
good bug reports, fixes, tests and docs are all welcome.

By taking part you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md).
Contributions are released under the project's
[GPL-3.0 license](LICENSE).

## Ways to help

- **Report a bug.** Use the [bug report form](https://github.com/bharathselvas/shelf/issues/new/choose).
  Say what you did, what happened, and your Android version. Leave your API key out.
- **Pick up an issue.** Look for
  [`good first issue`](https://github.com/bharathselvas/shelf/labels/good%20first%20issue)
  and [`help wanted`](https://github.com/bharathselvas/shelf/labels/help%20wanted).
  Comment first so two people do not do the same work.
- **Suggest something.** Start a
  [discussion](https://github.com/bharathselvas/shelf/discussions) or a feature
  request before writing a large change.
- **Improve the docs or tests.** These are always welcome.

## Set up

You need Flutter 3.47 (Dart 3.13), JDK 17 and the Android SDK.

```bash
git clone https://github.com/bharathselvas/shelf.git
cd shelf
flutter pub get
flutter run
```

Debug builds install as a separate app (`app.shelf.reader.phase2qa`), so they
never touch your real library.

Book search works without a key. Google Books search needs one of your own. To
use one while developing, copy `dart-define.example.json` to `dart-define.json` (ignored by git), fill in
the key and run `flutter run --dart-define-from-file=dart-define.json`.
**Never commit a key, a keystore or `android/key.properties`.**

## Before you open a pull request

```bash
dart format <the files you changed>
flutter analyze                                    # must be clean
flutter test                                       # offline and hermetic, must be green
flutter test --run-skipped --tags golden test/goldens   # if you touched UI
```

Then:

- Keep the pull request focused: one fix or feature.
- Add or update tests for behaviour you change.
- For UI changes, attach screenshots (light and dark) and check the screen at
  200% text. Regenerate goldens (`--update-goldens`) only for a visual change
  that was agreed beforehand, and look at the PNGs.
- Do not change the database schema (version 6) or the backup format (v5)
  without discussing it first.

## Ground rules for the code

The full list is in [AGENTS.md](AGENTS.md). The short version:

- Layers: `features/**/presentation` → `app/state` (`ShelfState`) →
  `domain` ← `data/local`, `data/google_books`.
- `lib/domain/` is pure Dart, with no Flutter imports.
- No state-management package and no UI kit. Build UI from the shared widgets in
  `lib/core/widgets`.
- Use `context.c.*` colours, `AppTextStyles`, `AppSpacing` and `AppRadii`
  instead of raw values, and `AppIcons` instead of `Icons.*`.
- A failed read is never shown as zero. Destructive actions ask first.
- The design is deliberately consistent: please discuss visual changes in an
  issue first. See [the design system](docs/design/shelf-design-system.md).

## Releases and F-Droid

Only maintainers publish releases (see `tool/release.sh`). Release builds must
be signed with the project's key so installed copies can update.

The repository includes F-Droid metadata under `fastlane/`, and a draft recipe
in [`docs/fdroid/`](docs/fdroid/app.shelf.reader.yml).

F-Droid does not allow the install permission the in-app updater uses, so its
build is made without it:

```bash
flutter build apk --release --dart-define=SHELF_UPDATES=false
```

That one flag turns off the updater in the app and removes
`REQUEST_INSTALL_PACKAGES` from the manifest (`android/app/src/noupdater/`).
Such a build needs no keystore. For releases, `tool/build_fdroid.sh` makes it with
F-Droid's own tools and signs it, so that F-Droid can check its build against ours
(see [SUBMITTING.md](docs/fdroid/SUBMITTING.md)).

## Questions

Ask in [Discussions](https://github.com/bharathselvas/shelf/discussions).
