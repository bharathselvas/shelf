# Android UI quality checklist

Use this before declaring any UI change in Shelf done. Mark items **N/A** with a
reason rather than skipping silently.

Official references:

- <https://m3.material.io/>
- <https://docs.flutter.dev/ui>
- <https://docs.flutter.dev/ui/adaptive-responsive>
- <https://docs.flutter.dev/ui/accessibility>

> **UI-freeze reminder.** This checklist verifies quality *within* the approved
> design — since 2026-12-11 the iOS-style design described in
> `shelf-design-system.md`, on every platform. Passing every item does not
> authorize a visual change. See § 12.
>
> iOS additions: tap targets are **44×44 pt** minimum (Shelf keeps 48 where a
> control already had it); every gesture-only action (long-press, swipe) is
> also an accessibility custom action; nothing truncates at 200% text; the
> screen goldens (`flutter test --run-skipped --tags golden test/goldens`) are
> reviewed in light, dark and large text.

---

## 1. Touch targets

- [ ] Every interactive element has a tap target of at least **44×44** logical
      pixels (iOS HIG; 48 where Material controls remain).
- [ ] Small-looking controls get an explicit `minimumSize` or
      `MaterialTapTargetSize.padded` rather than relying on defaults.
- [ ] The bottom nav (icon-only by design) still exposes each tab's label to
      screen readers and keeps a full-tab-width tap area.
- [ ] No two adjacent controls are close enough to mis-tap.

## 2. Text scaling and overflow

- [ ] Layout checked at **200%** font scale; nothing clips or overlaps.
- [ ] Text is not wrapped in `FittedBox` or pinned to a fixed container height
      to force it to fit.
- [ ] `Row`s with long text use `Expanded`/`Flexible` so the text wraps instead
      of overflowing.
- [ ] Long book titles, author names, and note text degrade gracefully
      (ellipsis or wrap) — this app has arbitrarily long titles.
- [ ] No `RenderFlex` overflow in logs or in widget tests.

### Two rules that came out of the Phase 1 polish pass

Both were found by rendering the app at 354dp (the width of the device the
work was verified on) at 200% text. They generalise.

- **Never use `FittedBox(fit: BoxFit.scaleDown)` to make text fit.** It hides
  the overflow by shrinking the text below the size the reader asked for —
  which is precisely what the system text-scale setting exists to control.
  Reflow instead: measure the content and change the layout.
- **A `Row` of two `Text`s needs *both* sides `Flexible`.** A `Text` will not
  give up its intrinsic width, so two of them in a row overflow as soon as
  either the content or the text scale makes them too wide together. This was
  the single most common cause of overflow in this app: the Settings `ABOUT`
  rows, the Profile dashboard stat rows and the book-length rows all had the
  same shape and all had the same fault.

### A control and its neighbours must fit, or they must be reallocated

A row of two controls that do not fit is not a row — one of them has to go
somewhere else, or be cut. Before squeezing them into a shared line, measure
what each needs and let one take the full width.

Shelf's shelf screen is the worked example: the four filter labels need 312dp
and the sort control 79dp, so the pair needs 403dp. Below that the labels take
the full width and the sort control moves to a line of its own. The rule that
generalises: **when two controls cannot share a line, give the primary one the
full width and move the secondary one — never clip the primary and never
leave it stranded on a line of its own beside the other.**

Measure it with `TextPainter` at the current text scale, and keep the
measurement beside the code that renders the control so the two cannot drift
apart. A hard-coded width will be wrong at some text size.

### A reload must not lose the reader's place

When a screen reloads because the reader changed a filter, a month, or a
selection, the scroll position is part of their context. Rebuilding the page
from scratch throws them back to the top, and every change costs a scroll to
find the thing they were looking at.

Shelf's Analytics screen reloads on a month change, and the position is now
restored afterwards, clamped to what the new content can scroll to. The
general rule: **if a control reloads the page, the reader's scroll position
survives it.**

### One screen, one view of the data

Two cards showing the same data — a strip over a period and a calendar over a
month — is not richer, it is confusing, and the reader has to work out which
one is authoritative. The Analytics screen showed both, and the period strip
was broken over long ranges (735 cells in one row, overflowing by 346 pixels).

The rule: **before adding a second view of data a screen already shows, check
whether the first one is being used correctly.** Fixing and merging beat adding.

### The narrow-layout sweep

`test/narrow_layout_sweep_test.dart` renders every screen and sheet at 354dp
and 400dp, at text scales 1.0, 1.5 and 2.0 — sixty combinations — and fails
on any layout overflow.

Run it after touching any layout:

```bash
flutter test test/narrow_layout_sweep_test.dart
```

Add any new screen or sheet to it. A layout bug of this kind is invisible in a
code review and invisible in a test that only asserts a widget exists; it only
shows up when the screen is actually laid out at the size and scale where it
occurs.

## 3. Keyboard and system back

- [ ] Text fields pad by `MediaQuery.viewInsetsOf(context).bottom` (the existing
      project pattern) so the keyboard does not cover the focused field.
- [ ] Tall forms are scrollable **and** bottom-padded.
- [ ] System back dismisses the top-most surface first (dialog → sheet → route).
- [ ] `mounted` is re-checked after `await`ing a dialog before `setState`.
- [ ] Navigation reaches every screen by the system back gesture, not only by
      in-app buttons.

## 4. Accessible semantics

- [ ] Icon-only controls have a semantic label or a tooltip.
- [ ] New shared widgets ship with `Semantics` from the first version.
- [ ] Semantic grouping is correct — related text reads as one unit, and
      decorative icons are excluded.
- [ ] Focus/traversal order follows reading order.
- [ ] State changes that are visual-only (a success snackbar, a newly-enabled
      button) are announced or otherwise perceivable.

## 5. Contrast

- [ ] Colour comes from `ShelfColors` roles via `context.c.*`, **never**
      `AppColors.*` directly.
- [ ] Text meets **4.5:1** (normal) / **3.1:1** (large, ≥18pt or ≥14pt bold);
      meaningful UI components meet 3:1.
- [ ] Checked in **both** light and dark themes.
- [ ] `inkSecondary` is not used on `primaryContainer` — use
      `onPrimaryContainerMuted` (the page-level ink measures 4.19:1 there, below
      the 4.5:1 floor).
- [ ] Chart series are distinguishable from each other and from the background.

## 6. Loading, error, and empty states

- [ ] Loading shows a progress indicator.
- [ ] Empty state explains what belongs here **and** how to add it — and is
      worded differently from the error state.
- [ ] A failed read shows `LoadFailure` with a real `onRetry` that re-runs the
      failed query.
- [ ] **No failed read is rendered as a zero.** "0 sessions" when the query
      failed is a confident falsehood about the reader's data.
- [ ] No blank screen is reachable in any state.

## 7. State synchronization

- [ ] Actions and counts update without leaving and re-entering the screen.
- [ ] Action labels are derived from shared state, not cached locally (e.g.
      "Add to Shelf" vs "On shelf").
- [ ] No duplicate submission path — the same write cannot fire twice.
- [ ] Background refresh (e.g. Settings stats) updates on the state revision.

## 8. Duplicate actions and accidental data loss

- [ ] Destructive actions confirm first.
- [ ] The confirmation **states the cost** (e.g. how many sessions will be
      lost), computed before the dialog opens.
- [ ] Import/export, which replaces everything stored, enumerates what will be
      replaced.
- [ ] No destructive action is reachable by a single accidental swipe or tap.
- [ ] A post-action confirmation names what happened, specifically.

## 9. Responsive behaviour

- [ ] Checked at the smallest supported width and the largest.
- [ ] Long content wraps or truncates rather than pushing the layout.
- [ ] No fixed-height container whose contents can exceed it.
- [ ] Any new sheet works with the keyboard open.

## 10. Resource disposal

- [ ] `State.dispose()` cancels timers, subscriptions, and controllers.
- [ ] `ScrollController`/`AnimationController`/`TextEditingController` are
      disposed; `SingleChildScrollView` with an explicit controller has one.
- [ ] No `setState` after dispose; `mounted` guarded after `await`.
- [ ] Streams/listeners cancelled; `StreamSubscription` disposed.
- [ ] Debounce timers cancelled on dispose (the `SearchSheet` 400 ms debounce is
      the reference pattern).

## 11. Screenshot regression

- [ ] A release build was installed and launched on a **device or emulator** if
      layout, spacing, colour, or typography changed.
- [ ] Light and dark both eyeballed.
- [ ] Installed APK signature matched before installing over an existing app
      (mismatch silently forces an uninstall and data loss); data backed up.
- [ ] `logcat` checked for `FATAL EXCEPTION` / `AndroidRuntime`.
- [ ] Geometry claims backed by a widget test asserting positions/insets — not
      just a screenshot.
- [ ] `flutter analyze` clean, `flutter test` green, `dart format` applied.

> **Known gap:** this repo has **no golden or screenshot tests**
> (`matchesGoldenFile` count is 0). Nothing automatically catches an unintended
> visual change today, so steps 1–11 are the only defence. Treat a visual diff
> you did not intend as a bug.

## 12. UI-freeze rule (authorisation, not verification)

> **Status:** the Phase 1 polish pass was explicitly authorised to fix the
> verified UI defects and improve layout, spacing, hierarchy and states. That
> authorisation covered those specific changes. The freeze remains the default
> for anything beyond them.

**Do not change screen layouts, navigation, spacing, typography, colours,
themes, card structure, or visual hierarchy without explicit authorization.**

- [ ] The change is bug-fix or behaviour-only, with **zero** visual difference —
      or explicit authorisation exists for the visual change.
- [ ] If a feature needs a visual element **and no existing pattern in
      `docs/design/shelf-ui-baseline.md` can carry it**, work has **stopped** and
      the question has been asked **before** designing anything.

Do not treat "this would look better", "it's inconsistent", or "Material would
do it this way" as authorization. Read
`docs/design/shelf-ui-baseline.md` § 1–7 for what is already approved, and match
it.