# Shelf — agent instructions

Flutter, Android-first, local-first reading tracker. **SQLite is the only
reader-data backend.** There is no account, cloud storage, sync, or Google
sign-in. Google Books is used only for optional public book discovery.

## UI direction — read this first

On **2026-12-11** the owner authorized an **iOS-style design on every platform,
Android included**. That redesign is now the approved UI, and it is a contract
like the one before it:

- **Do not change** layouts, navigation, spacing, typography, colours, themes
  or visual hierarchy without explicit authorization. "Material would do it
  this way" is not authorization.
- Build new UI from the shared primitives, not one-off widgets:
  `ShelfLargeTitlePage` / `ShelfSliverNavBar`, `ShelfGroupedSection` /
  `ShelfGroupedRow`, `ShelfSegmented`, `showShelfConfirm`,
  `showShelfActions` / `ShelfMoreButton`, `showShelfDatePicker`, `ShelfAvatar`,
  `Haptics`, `AppIcons` (never `Icons.*`).
- If a feature needs a visual element **no existing pattern can accommodate**,
  **stop and ask before designing it.**
- Gesture-only actions (long-press, swipe) must also be accessibility custom
  actions. Nothing may truncate or clip at 200% text: segmented controls fall
  back to wrapping, and grids measure their text.
- Screen goldens live in `test/goldens/` (tagged `golden`, skipped by default):
  `flutter test --run-skipped --tags golden test/goldens`. Regenerate with
  `--update-goldens` only for an authorized visual change, and review the PNGs.

Before touching UI, read `docs/design/shelf-design-system.md` (the iOS
conventions) and `docs/design/android-quality-checklist.md` (the pre-review
gate). `docs/design/shelf-ui-baseline.md` records the pre-redesign UI.

## Architecture — do not redesign

```text
features/**/presentation → app/state (ShelfState, ChangeNotifier) → domain/repositories
                                                                        ↑ implemented by
                                                          data/local, data/google_books
```

- `lib/domain/` is **pure Dart — zero Flutter imports** (enforced by grep).
- `ShelfBook` owns invariants (clamps `0..totalPages`, finish snaps to 100%,
  zero-page safe). `Book` is immutable. Status is
  `WANT_TO_READ` / `READING` / `FINISHED`.
- Repositories are `Future`-shaped. `ShelfState` enforces transition legality;
  unexpected repo errors become `false` + `lastError`, **never** a throw into
  the UI.
- `ShelfApp.state` is required — no hidden mock fallback. Tests use
  `test/test_state.dart`.
- **No** Riverpod / Bloc / GetIt / Freezed. **No** component or UI kit — do not
  add one.
- No direct SQLite imports under `lib/features/`.
- Schema is `shelfSchemaVersion = 6`; transfer is v5 and accepts v1–v5. Do not
  change schemas without explicit instruction.

See `feedback.md` for architecture notes and prior-phase context, and
`docs/database-schema.md` for schema detail.

## Conventions that are easy to break

- **Colour:** always `context.c.*` (`ShelfColors`) roles. `AppColors.*` is the
  raw palette and is unreadable on a dark scaffold.
- **Typography:** `AppTextStyles.*`. Styles carry **no colour** and leave
  `color` unset so they inherit.
- **Spacing:** `AppSpacing.*` / `AppRadii.*`. No raw literals for padding or
  radius. Sections apply `screenPadding` themselves.
- **Font:** Inter, bundled, weights 400/500/600/700 only.
- **A failed read is never a zero.** Use `LoadFailure` with a real `onRetry`.
- **Destructive actions confirm first** and state the cost in the copy.
- **No magic defaults** in new forms — leave new fields empty.

## Commands

```bash
export PATH="/home/bharath/flutter/bin:$PATH"

flutter analyze                       # must be clean
flutter test                          # full suite, must be green
dart format <changed files>

# Release build. Requires real signing credentials in android/key.properties
# (git-ignored, see android/key.properties.example) or via env vars. The build
# FAILS LOUDLY without them rather than silently signing with the debug key.
flutter build apk --release
```

`dart_test.yaml` keeps the default suite hermetic. Live Google Books tests are
tagged `network` and skipped unless you pass `--run-skipped`.

## Publishing an update

Raise `version:` in `pubspec.yaml`, `flutter build apk --release` (no
dart-define file: the APK is public), then `tool/release.sh "notes"`, which
creates a release on this repo. No API key is ever built in (BYOK). The app
side is `lib/core/update/` and `android/.../Updater.kt`. Publish only when the
owner asks.

## Signing — do not get this wrong

- Release signing credentials are **not** in the repo and must be provided via
  `android/key.properties` (git-ignored) or env vars.
- **Never commit** a keystore, `key.properties`, or `dart-define.json`.
  `dart-define.example.json` is a safe template.
- Installing over an app signed with a **different key silently fails** and the
  only remedy is uninstall — which **wipes user data**. Check SHA-256 of the
  installed cert against the new APK, and back up `app_flutter/shelf.db` first.

## Git

- Run `git status --short` before starting; there is uncommitted work in the
  tree. **Do not reset or discard it.**
- Do not commit on the user's behalf unless asked.
