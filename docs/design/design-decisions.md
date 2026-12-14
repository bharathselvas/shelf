# Shelf design decisions

**Status: approved implementation direction (2026-11-06).** The redesign brief
explicitly authorizes implementation of the warm-neutral, botanical, Inter-led
direction below. This log keeps those choices separate from observations in the
[UI baseline](shelf-ui-baseline.md).

## Owner-directed brand update (2026-11-07)

The owner requested changing the blue treatment to blue-purple (blurple). This
preserves screen structures, navigation, typography, and spacing except where
the current request explicitly approves refinements to the Shelf counts and
quote collection. Light surfaces remain white with `#5B5CE2` primary and pale
lavender containers; dark surfaces use deep blue-purple with coordinated
blurple accents. The launcher mark is an
open book with an S-shaped page motif.

## Collected lines feature direction (2026-11-20)

The owner approved a shuffle/by-book collection toggle, small book-cover
attribution, a personal quote category, favorites, and quote-image styling and
gallery export. Existing book quotes remain SQLite-owned; a data-preserving
schema migration adds favorites and personal quotes, and transfer format v4
preserves them. Export-image font choices remain within the bundled Inter
family and weights.

## Owner-approved refinements (2026-11-20)

**Observed before this refinement:** the arrangement control used Material
choice chips (including their selected check/ripple treatment); book-group
headings used a 36×48 cover; the collection had no cross-quote/book search; and
the root navigation used an opaque full-width bar.

**Approved changes:** replace the chips with an animated, check-free selector;
make grouped book covers more prominent; add a collapsible search over quote
text, book title, and author; reduce the Shelf add glyph while keeping its
48dp target; and use a floating blurred glass treatment for the bottom
navigation and its moving selected-tab indicator. Glass is restricted to the
navigation chrome, uses centralized light/dark semantic tokens, and falls back
to opaque theme surfaces when high contrast is enabled. Keep reading content
opaque and verify the blur on a representative Android device.

## Quote collection refinements

The owner requested a square quote export with sharp corners, more background
colors, and a mild gradient inspired by the supplied reference image; a
one-point-smaller collection heading; and a By book cover grid that opens the
selected book's quotes. The grid retains the Personal collection, search, and
favorites behavior. Quote-image colors use existing semantic theme and cover
palette colors, and the gradient can be turned off.

| ID | Decision | Status | Reasoning and consequence |
| --- | --- | --- | --- |
| D-01 | Use an editorial-minimal visual language over the existing blue/grey, card-led look. | Approved | Editorial hierarchy comes from type, whitespace, cover imagery, and restrained surface grouping—not decorative dashboard treatments. |
| D-02 | Use warm neutral surfaces and muted botanical green as the sole primary accent. | Approved | Warm neutrals support a reading-journal mood; low-chroma green gives actions/progress a calm recognizable emphasis. Semantic warning, danger, and data colours remain separate. |
| D-03 | Preserve `ThemeData` + `ColorScheme` + `ShelfColors` ThemeExtension + `AppTextStyles` + spacing/radii architecture. | Approved | Retune the existing centralized system; do not introduce a design system package, scattered styles, or new application architecture. |
| D-04 | Use bundled Inter for all roles; do not implement Source Serif 4. | Approved implementation constraint | The product direction now explicitly approves Inter for UI and body only. Editorial quality comes from hierarchy, whitespace, and cover treatment; no font dependency or asset change is justified. |
| D-05 | Treat dark mode as its own deep botanical/charcoal semantic surface system. | Approved | Use intentionally selected dark surfaces and contrast-tested accent/status pairs, not inversion. |
| D-06 | Keep reading content opaque; allow the owner-approved navigation-only glass treatment. | Approved exception (2026-11-20) | Navigation uses a translucent blurred pane and moving selected-tab indicator, with an opaque high-contrast fallback. Do not extend blur/translucency to reading content; verify contrast and representative-device performance. |
| D-07 | Keep Material 3 and Android conventions beneath the new visual layer. | Approved | Apple inspiration is about clarity and restraint, not reproducing iOS. Android back behavior, touch feedback, system bars, semantics, and familiar controls remain mandatory. |
| D-08 | Adapt layout to available window width and constrain reading-oriented content. | Approved | Select responsive layouts from actual constraints; validate text scale, split-window, and landscape rather than stretching phone layouts. |
| D-09 | Preserve the four root destinations, IndexedStack state, and pushed routes; redesign navigation presentation only. | Approved | Home, Shelf, Analytics, and Profile remain the root destinations. No navigation or product-flow complexity is added. |
| D-10 | Keep all existing truthfulness and recovery behavior visible. | Binding | Load failures remain failures with retry, destructive actions retain specific confirmation costs, and charts retain textual access. A visual redesign must not turn absent/failed data into a reassuring zero. |
| D-11 | Use component themes first; create shared widgets only for stable repeated behavior. | Approved | This respects the no-UI-kit constraint and prevents a redesign from creating a second component architecture. |
| D-12 | Require accessibility, edge-to-edge, and device verification before release. | Binding for implementation | The redesign affects contrast, typography, insets, focus, and layout. Screenshot/device checks must cover dark/light, 200% text, IME, narrow/wide windows, and long content. |

## Owner-approved quote share studio refresh (2026-11-27)

The owner supplied a quote-share-sheet reference and approved applying its
compact, image-first controls to the existing share studio. Keep the Collected
lines screen and its search, favorites, grouping, and quote-management flows
unchanged. Use a portrait preview with a 4:5 minimum ratio that grows to keep
long quote text readable; provide horizontally browsable background swatches,
three bundled-Inter styles, the existing gradient toggle, and a bottom action
row for save, copy, and share. Reuse Shelf semantic colors, text styles,
spacing, radii, Material feedback, and the existing Gallery/share APIs. Do not
add the reference's Google Fonts, palette, auto-size, or gallery dependencies.

## Pre-redesign audit

The following were observations of the existing implementation before the
redesign; they are not claims about the current visual state.

### Observed strengths

- `ShelfColors` is already a semantic `ThemeExtension` with light/dark values;
  feature code uses `context.c` rather than `AppColors` directly.
- `AppTheme` centrally themes core Material surfaces, navigation, dialogs,
  sheets, inputs, buttons, chips, feedback, and text selection.
- Typography is centralized and colour-free; Inter is bundled at actual used
  weights (400/500/600/700), avoiding runtime font fetching.
- A single 4dp spacing/radius scale exists and feature code uses it.
- `LoadFailure`, retry behavior, destructive confirmations, keyboard-aware
  sheets, persisted appearance choice, and icon semantics are established.
- Existing narrow-layout and theme/widget tests are evidence that the project
  already values visual behavior, even though this task did not rerun them.

### Gaps and risks identified before implementation

- Current raw palette and semantic values are purple-led, with cool grey
  surfaces; this conflicts with the requested botanical/warm direction.
- Current type scale is functional but all-Inter and relatively compact; it
  lacks a defined editorial display role and wider prose measure policy.
- The current `ColorScheme` exposes only a small subset of the richer semantic
  roles. A migration must map Material roles and `ShelfColors` consistently.
- Current navigation is compact-phone bottom navigation. There is no app-level
  adaptive navigation policy or shared content-width wrapper.
- `SafeArea` and IME handling exist, but edge-to-edge is not yet a documented,
  verified system-bar strategy.
- Current card/border usage must be reviewed screen by screen; the future
  system should use surfaces to group meaning, not as a default wrapper.
- Blur/transparency has no established Shelf implementation and must not be
  introduced without a measured prototype and opaque fallback.

## Implementation and verification status

The redesign brief approves the warm-neutral/botanical direction, Inter-only
typography, opaque surfaces, and responsive presentation while preserving the
existing root navigation and product behavior. The current implementation
retunes semantic light/dark palette roles and shared Material themes, adds
constrained content framing, and reflows Home, Shelf, Analytics, Profile, Book
Details, Reading History, Goals, and Settings layouts.

Automated analyzer and test results are recorded in the implementation
handoff. Device screenshots and hands-on light/dark, navigation, keyboard, and
system-inset review remain release gates. The connected device already has
`app.shelf.reader` installed with a different signing certificate from the
local debug APK; do not install over it or uninstall it to obtain screenshots.

## Owner-approved Book Detail redesign

The owner explicitly approved a Book Detail-only visual redesign. The earlier
global design-system direction remains in force elsewhere; this focused screen
uses an editorial warm canvas, a blurred cover backdrop with an opaque fallback,
sharp cover art, and a centralized serif display style. Dark Book Detail uses
an AMOLED-black canvas with opaque elevated surfaces. Material 3, app-wide
Inter typography, semantic `ShelfColors`, spacing/radius tokens, local-first
storage, and the existing state/repository architecture remain unchanged.

The new source picker exposes Bought, Gift, Library, Borrowed, Free, and saved
custom sources. Price is persisted only for Bought and paid custom sources;
the date remains optional. Locale-derived currency is selected for a new
Bought record and can be changed. Catalogue retail pricing stays separate.
Missing page counts are fetched through `BookRepository`; when unavailable, a
single manual entry is offered and persisted.

The detail screen has a single session-first primary action, read-only current
progress, and a separate total-page edit action. Current-page changes remain on
Home; finishing stays in the overflow menu above 90% progress. The detail
screen retains one private rating/note, gives saved quotes an editorial
quotation treatment, and keeps missing stats/bookmarks/synopsis compact.
Finishing includes haptic feedback and a brief in-app confetti moment.
Acquisition columns are added in schema v6; transfer v5 carries them while
older transfer files import with safe legacy defaults.

## Owner-approved Profile / Stats redesign

The owner authorized a Profile-only redesign with a reader hero, streak and
daily goal, a GitHub-style yearly reading heatmap, motivating empty states, and
a Book Sources summary. Keep the existing
blue-purple brand accent and semantic theme system; use the approved warm
Profile canvas, centralized serif heading role, and Inter for interface text.

The heatmap belongs below the goal/streak hero on Profile. Analytics removes
its monthly heatmap and instead links to Profile. The current-year view is a
52-week range ending today; year chips show past calendar years. Cell labels
contain no day numbers, and session minutes are split at local midnight.
Book Sources is lifetime-only and source rows filter the local Shelf.

## Owner-approved Analytics redesign

Analytics owns period recaps and period navigation. Its Week / Month / Year /
All selector recomputes sessions, charts, habits, goal progress, spending and
insights from the in-memory one-pass selector. The Reading activity row
navigates to the Profile heatmap. Period arrows stop at the current period.

Book-source rows filter the local Shelf. Lifetime and period totals remain
grouped by currency because Shelf has no exchange-rate service. Period spending
uses `acquiredDate`; books with no date remain in lifetime totals only. The
daily 20-minute ring is a display-only default, not a persisted reader preference.
Cost-per-hour is withheld until at least one hour of recorded reading exists.

## Owner-approved visual refresh (2026-12-12)

The owner asked for, and approved a plan for, a more attractive Home, Book
Detail, Analytics, Profile and Quotes, black bars, and a quote card modelled on
the BitChord player's "Share lyrics" card.

- **Artwork backdrop** (`core/images/artwork_backdrop.dart`) is the one new
  visual element: a book cover decoded at 128 px, box-blurred three times off
  the UI isolate, cached by URL and drawn under a dark shade
  (`ShelfColors.artworkScrim`, 34→48→64% black). Without a cover the book's
  `coverColorsFor(id)` palette is used. White type on it uses `onArtwork` /
  `onArtworkSecondary`. Used by the Home hero, Quote of the day, the Book
  Detail header and the share card. It replaces Book Detail's live
  `ImageFiltered` blur, which re-ran every scroll frame.
- **Bars:** `navigationGlass` matches the canvas (black in dark mode) so the
  nav bar and tab bar no longer read as a grey band.
- **Home:** date overline, greeting on one line and the name large on the
  next; Today / Streak / This week tiles (stacked at large text); artwork hero.
- **Book Detail:** artwork header with progress / pages left / time to finish,
  and Progress · Notes · About tabs instead of one long column.
- **Heatmap:** levels are relative to the reader's own 95th-percentile day
  (`heatScaleMax` / `relativeHeatLevel`), drawn on `heatScale`; years start at
  the first year with reading. This supersedes the absolute bands for the
  Profile heatmap only; tooltips and semantics still give exact minutes.
- **Quotes:** By book is first and the default. The share sheet renders the
  card with `dart:ui` (`QuoteCardRenderer`): Story 1080×1920 with a frosted
  panel, or Card 1080 wide fitted to the quote, type chosen from a size ladder
  (96→32) whose floor grows the card instead of shrinking the type.
  Reimplemented from BitChord's proportions (GPL-3; no code copied).
- **Profile photo** is picked from the gallery, cropped square to 512 px and
  kept at `<documents>/avatar/avatar-<n>.png`; its `file:` URI goes in the
  existing `avatar_url` column. Export carries the path, not the photo.
