# Shelf UI baseline

A description of the Shelf UI **as it exists in this repository**. It exists so
future work can match the current appearance instead of reinterpreting it.

This is a record, not a proposal. Every value below was read from source at the
time of writing. Where something is absent, it is listed as absent rather than
invented. Where a defect was actually observed, it is recorded as observed —
unverified suspicions are marked as such.

- Audited: `main` branch, Flutter SDK `^3.13.0`, Material 3 (`useMaterial3: true`)
- Evidence sources: `lib/core/theme/*`, `lib/core/constants/app_spacing.dart`,
  `lib/main.dart`, `lib/features/**/presentation/**`, `test/**`
- No Figma link, design file, or stored screenshot set exists in this repo.

---

## 1. Navigation

A single root shell, `ShelfRootScreen` (`lib/main.dart:463`), holds four screens
in an `IndexedStack` with a custom bottom navigation bar (`_ShelfBottomNav`,
`lib/main.dart:495`). Tab state is local (`_selectedIndex`), so tab switches
preserve scroll position and in-progress state.

| Tab | Screen | File |
| --- | --- | --- |
| Home | `HomeScreen` | `lib/features/home/presentation/screens/home_screen.dart` |
| Shelf | `ShelfScreen` | `lib/features/shelf/presentation/screens/shelf_screen.dart` |
| Analytics | `AnalyticsScreen` | `lib/features/analytics/presentation/screens/analytics_screen.dart` |
| Profile | `ProfileScreen` | `lib/features/profile/presentation/screens/profile_screen.dart` |

Navigation labels are `Home`, `Shelf`, `Analytics`, `Profile`
(`lib/main.dart:527-548`).

Pushed (non-tab) routes include `SettingsScreen`, `ReadingHistoryScreen`,
`GoalsScreen`, and `BookDetailScreen`.

### Startup and failure shells

`lib/main.dart` also defines these, and they are part of the shipped UI:

- `ShelfStartupFailureApp` — local database startup failure
- `_InitErrorScreen` — failed initialisation

---

## 2. Typography

Defined once in `lib/core/theme/app_text_styles.dart`. Two rules are explicit
in that file and must continue to hold:

1. **Typography carries no colour.** Styles were previously baking in a
   light-mode ink, which rendered dark-on-dark once dark theme shipped. Colour
   now comes per call site from the active theme (`context.c.ink`,
   `context.c.inkSecondary`, `context.c.inkTertiary`).
2. **Styles leave `color` unset** so a bare style inherits the enclosing
   `DefaultTextStyle` / `TextTheme`.

| Style | Size | Weight | Extra |
| --- | --- | --- | --- |
| `displayLarge` | 28 | 700 | letterSpacing -0.5 |
| `displayMedium` | 24 | 700 | letterSpacing -0.3 |
| `headlineLarge` | 20 | 700 | |
| `headlineMedium` | 18 | 600 | |
| `headlineSmall` | 16 | 600 | |
| `titleLarge` | 15 | 600 | |
| `titleMedium` | 14 | 500 | |
| `bodyLarge` | 14 | 400 | height 1.6 |
| `bodyMedium` | 13 | 400 | height 1.5 |
| `bodySmall` | 12 | 400 | |
| `labelLarge` | 14 | 600 | |
| `labelMedium` | 12 | 500 | |
| `labelSmall` | 11 | 500 | letterSpacing 0.5 |
| `caption` | 11 | 400 | |
| `sectionHeader` | 11 | 600 | letterSpacing 0.8 |

Font family is **Inter**, bundled as an asset (not `google_fats`), with weights
400/500/600/700 only — see `pubspec.yaml`. Those are the only weights available;
using 300 or 800 will silently fall back.

`TextStyle` is immutable, so these are `static final` built once, deliberately,
because they are read inside `GridView`/`ListView` `itemBuilder`s.

---

## 3. Colour

Colour is a **`ThemeExtension`**, not a set of constants —
`ShelfColors` (`lib/core/theme/shelf_colors.dart`), read via `context.c` /
`ShelfColors.of`.

The raw palette in `lib/core/theme/app_colors.dart` is theme-agnostic and is
**not** for direct use in widgets. `AppColors.textPrimary` is dark ink and is
unreadable on a dark scaffold; widgets ask the theme for a *role*
(`context.c.ink`) so one definition serves both brightnesses.

`ShelfColors.light` and `ShelfColors.dark` have identical structure; only role
values change, so no screen needs redesigning to be readable in dark mode.
`ShelfColors.of` falls back to the light palette when rendered outside a themed
subtree, so a bare `MaterialApp` in a test still gets readable colours.

Role tokens include: `ink`, `inkSecondary`, `inkTertiary`, `onPrimary`, `card`,
`cardMuted`, `sheet`, `border`, `divider`, `track`, `primary`,
`primaryContainer`, `onPrimaryContainer`, `onPrimaryContainerMuted`,
`readingTag` / `readingTagBg`, `finishedTag` / `finishedTagBg`,
`wantTag` / `wantTagBg`, `danger` / `dangerBg`, `success` / `successBg`,
`chartLine`, `chartSecondary`, and categorical chart hues for the genre donut.

`onPrimaryContainerMuted` exists for a measured reason, recorded in the source:
`inkSecondary` measured **4.19:1** on the light `primaryContainer`, below the
4.5:1 floor, so borrowing the page-level ink cost contrast wherever it happened.

---

## 4. Spacing and radii

`lib/core/constants/app_spacing.dart` is the single source:

```
xs 4 · sm 8 · md 12 · lg 16 · xl 20 · xxl 24 · xxxl 32
screenPadding 20 · cardPadding 16 · cardRadius 16 · bottomNavHeight 64
```

`AppRadii`: `xs 4 · sm 8 · md 12 · lg 16 · xl 20 · xxl 24 · pill 100`

`bottomNavHeight = 64` is documented in-source as matching the custom
`_ShelfBottomNav`. Changing one without the other desynchronises them.

`screenPadding = 20` is the horizontal screen inset. Sections that lay out their
own content are expected to apply it themselves — see the defect in §9.

---

## 5. Reusable components

One widget is shared across features:

**`LoadFailure`** — `lib/features/shared/presentation/widgets/load_failure.dart`

The single way Shelf says "this did not load". Analytics, Reading History and
Goals each had their own private copy, and they drifted (two had no `Semantics`
wrapper, one lost its retry button). It exists to enforce the rule that **a
failed read is never rendered as a zero**. `message` is passed in rather than
derived, because the honest sentence depends on what the screen was reading;
`onRetry` is required, because a failure the reader cannot act on is barely
better than a silent one; `centered` defaults true for whole-screen failures.

Feature-local components that recur and are worth knowing before adding a new
one:

| Component | File |
| --- | --- |
| `ShelfTabBar` (All / Want / Reading / Finished + sort) | `features/shelf/.../shelf_tab_bar.dart` |
| `SearchSheet` (debounced Google Books search) | `features/shelf/.../search_sheet.dart` |
| `BookCoverWidget` (cover + placeholder + status badge) | `features/book/.../book_cover_widget.dart` |
| `TodaySummary` (today/streak cards) | `features/home/.../today_summary.dart` |
| `ReadingProgressBar` | `features/home/.../reading_progress_bar.dart` |
| `PageStepperWidget` | `features/home/.../page_stepper_widget.dart` |
| `MonthlyActivityHeatmap` (monthly activity grid + legend) | `features/analytics/.../monthly_activity_heatmap.dart` |
| `SelectedDayDetail` (the tapped day's sessions) | `features/analytics/.../selected_day_detail.dart` |
| `MonthlyBars`, `PaceChart`, `GenreDonutChart` | `features/analytics/.../` |
| `ReadingSessionPanel`, `SessionEditorForm` | `features/session/.../` |
| `BookContentSections`, `BookContentEditor` | `features/book/.../` |
| `ProfileDashboard` | `features/profile/.../` |
| `GoalEditor` | `features/goals/.../` |

---

## 6. Interaction patterns present in the app

These are established patterns. Follow them rather than inventing a variant.

**Debounced search.** `SearchSheet` debounces keystrokes 400 ms
(`search_sheet.dart:49`); an explicit submission skips the wait. A new
keystroke-driven search supersedes an in-flight one, and the query is remembered
so the error state's Retry re-runs *what actually failed*.

**Loading → error → retry → success**, with a loading indicator, an honest
error message, and a Retry control that re-runs the exact failed query.

**Destructive actions confirm first, and state the cost.**
`ShelfScreen._confirmRemove` (`shelf_screen.dart:340`) reads the session count
*before* showing the dialog so the copy can say exactly what will be lost.
`BookDetailScreen._confirmDeleteContent` (`book_detail_screen.dart:385`) follows
the same shape and capitalises its post-delete snackbar specifically.

**Import is destructive and says so.** Import replaces everything stored; it is
gated behind a confirmation that enumerates what will be replaced.

**Keyboard-aware sheets.** Sheets that host a text field pad by
`MediaQuery.viewInsetsOf(context).bottom` so the keyboard does not cover the
field (`search_sheet.dart:182`, `book_detail_screen.dart:496,537`,
`book_content_editor.dart:107,274,370`, `profile_screen.dart:253`,
`reading_history_screen.dart:223`).

**Semantics on icon-only controls.** The bottom nav renders icons without text
labels by design and exposes the label to screen readers via the semantic label
instead (`main.dart:584-589`). `Semantics` appears in 15 files.

**Theme persistence.** Appearance choice is stored and reapplied across
force-stop/restart (verified on-device).

---

## 7. The monthly reading activity heatmap

The Analytics screen's single view of *when* the reader reads. One card,
headed "READING ACTIVITY", holding a month-shaped grid of small rounded
squares whose fill is that day's reading intensity.

**What a day is.** A day is active when at least one persisted reading session
*started* on that local calendar day. The day's figures are the sum of
`ended_at - started_at` for duration, the sum of `max(end_page - start_page, 0)`
for pages, and the count of sessions. The source is the `reading_sessions`
table and nothing else — page *progress* (`shelf_entries.current_page`) is a
reader's current position, not a history of reading, so it is never summed
alongside the session pages.

**Where the definition lives.** `lib/domain/services/activity_intensity.dart`,
in the domain layer, because the scale is a statement about the reader's data
rather than about how it is drawn. The widget and the legend both ask it, so a
band cannot be defined twice with two meanings.

**The bands are absolute.**

| band | minutes | meaning |
|------|---------|---------|
| 0 | 0 | no reading |
| 1 | 1–15 | light |
| 2 | 16–30 | moderate |
| 3 | 31–60 | heavy |
| 4 | 60+ | highest |

Absolute, not relative to the reader's best day: a relative scale would show a
reader with one 12-minute session as their "busiest ever", which claims a
record the data does not support. Because the bands are absolute, a colour
means the same amount of reading in every month, so two months can be compared.

**Local days, not UTC days.** The repository groups on
`date(started_at, 'localtime')`, which converts each stored UTC instant to the
reader's own day *before* grouping. A session started at 23:40 local stays in
the evening it was read, and the conversion is applied to the instant itself, so
it stays correct across daylight-saving transitions.

**A session crossing midnight** is attributed in full to the day it *started*.
Splitting it would either double-count its time or invent a session that was
never recorded.

**The grid is Monday-first**, shaped like the month it shows: the first day
sits in the column of its own weekday, the last week is completed with blank
positions, and the days outside the month are blank rather than cells for
another month's dates.

**Month navigation** is a pair of arrows beside the month name. The current
month is the newest selectable month — there is no reading recorded in the
future — so the forward control is disabled there, and the month is *clamped*
as well, so the guarantee does not rest on the control being disabled.

**Tapping a day** selects it and shows that day's sessions beneath the grid:
the date, the session count, the duration and the pages, and each session's
book. A day with no reading says so honestly rather than showing zeroes.

**Day numbers** are shown when they fit the cell at the reader's current text
scale, and dropped when they do not. They are never shrunk below the size the
reader asked for; the date remains available from the tooltip, the semantics
and the selected-day detail.

---

## 8. Charts

Charting uses `fl_chart ^0.69.0`. Charts are custom-drawn widgets under
`features/analytics/presentation/widgets/`, themed through `ShelfColors`
chart roles (`chartLine`, `chartSecondary`, categorical hues), not left on
library defaults. Aggregates are computed as SQL `GROUP BY` queries in the
repository so the heatmap costs one grouped scan per range instead of loading a
year of sessions into Dart.

---

## 9. Testing surface

- `flutter analyze` and `flutter test` are the verification gates; see the
  current test run rather than relying on a stale count.
- Widget tests: `prototype_flow_test.dart`, `theme_and_profile_ui_test.dart`,
  `reading_session_widget_test.dart`, `analytics_screen_test.dart`,
  `widget_test.dart`.
- Activity heatmap: `monthly_activity_heatmap_test.dart` (the grid),
  `activity_heatmap_navigation_test.dart` (the month navigation),
  `activity_intensity_test.dart` (the scale),
  `daily_activity_aggregation_test.dart` (the aggregation).
- `dart_test.yaml` keeps the default suite hermetic; the live Google Books
  suite is tagged `network` and skipped unless run with `--run-skipped`.

---

## 10. Verified gaps and defects

Each was observed and, where it was fixed, regression-tested. Listed so they
are not reintroduced.

1. **No golden or screenshot tests.** No `test/goldens/` directory and no
   `matchesGoldenFile` call exists in the repo. Nothing currently detects an
   unintended visual change. See the checklist in
   `docs/design/android-quality-checklist.md`.
2. **No `RepaintBoundary` anywhere** (`grep -rn RepaintBoundary lib/` → 0).
   Large scrollables such as `ShelfScreen` and `AnalyticsScreen` have no
   isolation between animating and static regions. *Not fixed — a performance
   change, not a correctness one, and it was outside the Phase 1 scope.*
3. **Touch targets are mostly implicit.** Analytics month navigation now has
   an explicit 48×48dp target, and the bottom nav's `_NavItem` has a 60×64dp
   target with a screen-reader label. Many other controls still rely on
   Material defaults; a complete device-level touch-target audit remains open.
   The external metadata links in Book Detail have a 48dp target and semantic
   label.
4. **Section-level padding is applied inconsistently.** The Settings `ABOUT`
   block was the only block rendering flush to the screen edge, clipping its
   right-aligned values. Fixed; pinned by a test asserting the exact inset
   (`prototype_flow_test.dart`, "the ABOUT rows respect the screen inset").
5. **Analytics OVERVIEW row is tight.** *Fixed.* The four stat columns were a
   single `Row` of `Expanded`s whose value and label were each wrapped in
   `FittedBox(fit: BoxFit.scaleDown)`. That silenced every overflow, but at
   200% text scale it also squeezed the text back down to fit — silently
   cancelling the accessibility setting the reader had just turned on. The row
   now measures its content and reflows onto two columns, then one, keeping the
   text at the size it was asked to have. Pinned by
   `test/analytics_overview_layout_test.dart`.

### Fixed during the Phase 1 polish pass

These were found by rendering the app at realistic narrow widths and large text
scales — see §10 — and are now regression-tested.

6. **`monthly_bars.dart` overflowed at 200% text scale.** The chart frame was a
   flat 104px with an 18px label allowance measured against a 10px label, so at
   200% the label outgrew its allowance. The frame is now derived from the
   label as it actually measures.
7. **The Analytics period selector broke a label mid-word.** Five equal
   segments meant each got a fifth of the row, narrower than the word "Month",
   so it rendered as "This Mont h". The segments are now sized by their own
   content and reflow onto as many rows as they need.
8. **The genre and book-length cards were squeezed side by side.** On a narrow
   phone each card was left with about 124dp and the "Short (<250p)" rows
   overflowed. They now stack when there is not room for both.
9. **`Row(spaceBetween, [Text, Text])` is the recurring overflow.** Every
   label/value pair of that shape — Settings `ABOUT`, the Profile dashboard
   stat rows, the book-length rows — overflowed at large text scales, because
   neither text can shrink. Both sides are now `Flexible`.
10. **Two more `FittedBox(scaleDown)` were shrinking text at large scales**
    (the Home summary figures and the Profile stat tiles). The same
    accessibility fault as #5; both now reflow.
11. **The shelf's filter tabs were cut mid-word.** The strip was a horizontally
    scrolling row, and at 354dp the fourth label was sliced to "Fir" right
    beside the sort control. A clipped word read as a rendering fault rather
    than as something scrollable. The strip now wraps, so every filter is
    fully readable and nothing is cut.
12. **The period activity strip overflowed.** The old week-column heatmap
    laid out one cell per day across the whole selected period, in a single
    row. Over a two-year range that is 735 cells in 300dp: it overflowed by
    346 pixels. "This Year" and "All Time" were broken. The strip is gone; the
    monthly heatmap replaced it, and the period selector now drives the
    figures rather than a strip.
13. **The month calendar had no intensity legend and no bound on paging
    forward.** The reader could page into the future indefinitely, onto months
    with no reading in them. The forward control is now disabled at the
    current month, and the month is clamped as well, so the guarantee does not
    rest on the control being disabled.
14. **A reload threw the reader back to the top of the page.** Changing the
    month reloads the screen, and the page jumped to the top, so every month
    change cost a scroll down to the heatmap again. The scroll position is now
    kept across a reload, clamped to what the new month can scroll to.
15. **A session shorter than a minute was banded as "no reading".** The
    intensity scale compared whole minutes, so a 20-second session floored to
    zero minutes and was drawn as an empty cell while the day itself counted as
    active. Any positive duration is now at least band 1.
16. **The filter tabs and the sort control could not share a row.** Measured on
    a 354dp screen the four labels need 312dp and the sort control another
    79dp — 403dp for the pair against 354dp of screen, so they could never
    share a line. Forcing them onto one is what left "Finished" stranded on a
    second row beside the sort button.

    The arrangement now follows the space. While both fit they stay side by
    side, exactly as before — which is every phone of 403dp or wider, so the
    approved layout is untouched. Below that the labels take the full width
    (all four still fit on one line at 354dp) and the sort control moves onto
    a line of its own above them, keeping the filters next to the shelf they
    filter.

    The decision is measured, not guessed: `ShelfTabBar.naturalWidth` asks the
    strip how wide it needs to be at the reader's current text scale, beside
    the code that renders it so the two cannot drift apart.
17. **Analytics month navigation overflowed at larger text scales.** The
    current-month marker was an unbounded sibling of the month heading, so the
    row overflowed at 1.5× and 2× text. The heading now measures both labels at
    the active text scale and moves the marker below the month when they cannot
    share a line. The navigation targets are explicitly 48×48dp.
18. **The activity card had lost its section label.** The approved
    "READING ACTIVITY" heading is restored above the month controls and is
    pinned by `analytics_screen_test.dart`.

---

## 11. Layout at narrow widths and large text scales

The device this work was verified on is **354dp wide** (1240px at density
560), which is narrower than the 448dp Pixel used earlier. That is narrow
enough that layouts which looked fine on the Pixel did not fit.

`test/narrow_layout_sweep_test.dart` now renders **every screen and sheet**
(Home, Shelf, Analytics, Profile, Settings, Reading History, Goals, Book
Detail, the search sheet and the session editor) at 354dp and 400dp, at text
scales 1.0, 1.5 and 2.0 — sixty combinations — and fails on any layout
overflow. It is the test that found defects 6–10 above.

Two rules came out of it, and they generalise beyond this app:

- **Never use `FittedBox(fit: BoxFit.scaleDown)` to make text fit.** It hides
  the overflow by shrinking the text below the size the reader asked for, which
  is exactly what the text-scale setting is for. Reflow instead.
- **A `Row` of two `Text`s needs both sides `Flexible`.** A `Text` will not
  give up its intrinsic width, so two of them in a row overflow as soon as
  either the content or the text scale makes them too wide together.
- **Prefer wrapping to scrolling for a short, fixed set of options.** The
  shelf's four filter tabs were a scrolling row, and the only visible sign of
  that was a label cut mid-word. There are four of them; they fit on a second
  row on any phone, and a complete list beats a hint that a third of it is
  hidden.

No Figma source, design-token export, or stored screenshot set exists in this
repository. Anything not observable in the code above was not inspected.