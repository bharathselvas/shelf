# Verification: performance, screenshots, visual regression

Project-specific. This file is about producing *evidence* that a UI change is
safe, not about asserting that it looks right.

---

## Screenshot comparison and visual regression

**Official:** Flutter's `matchesGoldenFile` renders a widget to an image and
compares it to a stored golden. It is the standard way to detect unintended
visual change.

Project-specific:

- **This repo currently has no golden or screenshot tests.** There is no
  `test/goldens/` directory and no `matchesGoldenFile` call anywhere in `test/`.
  Nothing today detects an unintended visual change. That is a known gap, not a
  licence to change the UI freely — see the UI-freeze rule.
- If you are asked to add visual regression coverage, goldens must be generated
  on a pinned platform and font environment, or they will flake. Golden churn
  is a signal to stop and review, not to re-record and move on.
- A screenshot in a summary is **not** evidence of correctness. It proves a
  pixel was produced. Assert behaviour with a widget test instead; use
  screenshots for human review of appearance.

## Reading evidence

Project-specific, learned from prior work on this app:

- A release build on a real device catches what tests do not: padding that
  runs to the screen edge, values clipped at the right margin, dark-theme
  contrast. Build `flutter build apk --release`, install, screenshot.
- Installing over an existing app requires a **matching signing key**; a
  different key silently forces an uninstall (and data loss). Check the
  installed cert's SHA-256 against the new APK's before installing, and back up
  `app_flutter/shelf.db` first.
- `adb logcat` grep for `FATAL EXCEPTION` / `AndroidRuntime` after launch to
  confirm a clean start. A build that "looks fine" can still be throwing.
- Verify AOT, not JIT: a release APK should **not** contain `kernel_blob.bin`
  and **should** contain `libapp.so`. If you're debugging behaviour differences,
  confirm you're running the release build you think you are.

## Widget-test assertions for UI claims

- Assert **geometry** when the claim is about layout — e.g. a section's left
  edge equals `AppSpacing.screenPadding` and its right-aligned value stops at
  `width - screenPadding`. Asserting "inside the screen" is too weak; an
  unpadded row still ends exactly at the edge and passes such a check.
- Set `tester.view.physicalSize` when a claim is width-dependent; the default
  test surface will not reproduce a layout that only overflows on a device.
- `pumpAndSettle` surfaces `RenderFlex` overflow as a thrown error during the
  test — that is a feature; do not suppress it.

## UI performance

**Official:** Flutter performance work usually starts with reducing rebuild
scope and overdraw. `RepaintBoundary` isolates repaints; `const` constructors
and `static final` styles avoid per-frame allocation; `ListView.builder`/
`GridView.builder` build lazily.

Project-specific:

- **There is currently no `RepaintBoundary` in `lib/`** (`grep -rn RepaintBoundary lib/`
  → 0). Large scrollables (`ShelfScreen`, `AnalyticsScreen`) have no repaint
  isolation between animating and static regions. Adding one is a performance
  improvement, not a visual change — but it must not alter layout or the frozen
  UI.
- `AppTextStyles` entries are `static final` **on purpose**: they are read inside
  `GridView`/`ListView` `itemBuilder`s, so rebuilding them per item is a real
  cost. Do not convert them to getters or recompute per use.
- Analytics aggregates are computed as SQL `GROUP BY` in the repository so the
  heatmap and calendar cost one grouped scan per range, not a full Dart-side sum.
  Keep chart data sources out of `build` where practical.
- Measure before optimising: use the Flutter DevTools performance view or
  `flutter run --profile`. Do not add `RepaintBoundary`/`const` speculatively
  and call it a fix.

## Pre-review gate

Before considering any UI change done:

1. `flutter analyze` — clean.
2. `flutter test` — full suite green (the suite skips the live-network Google
   Books tests by default; that is intentional).
3. `dart format` the changed files.
4. Walk `docs/design/android-quality-checklist.md`.
5. If you touched layout, spacing, colour, or typography: build release,
   install on a device, and screenshot. If you touched only behaviour, say so
   and skip the device step.