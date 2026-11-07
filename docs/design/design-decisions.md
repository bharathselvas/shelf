# Shelf design decisions

**Status: approved implementation direction (2026-11-06).** The redesign brief
explicitly authorizes implementation of the warm-neutral, botanical, Inter-led
direction below. This log keeps those choices separate from observations in the
[UI baseline](shelf-ui-baseline.md).

| ID | Decision | Status | Reasoning and consequence |
| --- | --- | --- | --- |
| D-01 | Use an editorial-minimal visual language over the existing violet/grey, card-led look. | Approved | Editorial hierarchy comes from type, whitespace, cover imagery, and restrained surface grouping—not decorative dashboard treatments. |
| D-02 | Use warm neutral surfaces and muted botanical green as the sole primary accent. | Approved | Warm neutrals support a reading-journal mood; low-chroma green gives actions/progress a calm recognizable emphasis. Semantic warning, danger, and data colours remain separate. |
| D-03 | Preserve `ThemeData` + `ColorScheme` + `ShelfColors` ThemeExtension + `AppTextStyles` + spacing/radii architecture. | Approved | Retune the existing centralized system; do not introduce a design system package, scattered styles, or new application architecture. |
| D-04 | Use bundled Inter for all roles; do not implement Source Serif 4. | Approved implementation constraint | The product direction now explicitly approves Inter for UI and body only. Editorial quality comes from hierarchy, whitespace, and cover treatment; no font dependency or asset change is justified. |
| D-05 | Treat dark mode as its own deep botanical/charcoal semantic surface system. | Approved | Use intentionally selected dark surfaces and contrast-tested accent/status pairs, not inversion. |
| D-06 | Keep content surfaces opaque; do not introduce broad translucency or blur. | Approved | The redesign brief prioritizes opaque surfaces. Any future floating treatment requires separate approval, an opaque fallback, contrast checks, and representative-device performance verification. |
| D-07 | Keep Material 3 and Android conventions beneath the new visual layer. | Approved | Apple inspiration is about clarity and restraint, not reproducing iOS. Android back behavior, touch feedback, system bars, semantics, and familiar controls remain mandatory. |
| D-08 | Adapt layout to available window width and constrain reading-oriented content. | Approved | Select responsive layouts from actual constraints; validate text scale, split-window, and landscape rather than stretching phone layouts. |
| D-09 | Preserve the four root destinations, IndexedStack state, and pushed routes; redesign navigation presentation only. | Approved | Home, Shelf, Analytics, and Profile remain the root destinations. No navigation or product-flow complexity is added. |
| D-10 | Keep all existing truthfulness and recovery behavior visible. | Binding | Load failures remain failures with retry, destructive actions retain specific confirmation costs, and charts retain textual access. A visual redesign must not turn absent/failed data into a reassuring zero. |
| D-11 | Use component themes first; create shared widgets only for stable repeated behavior. | Approved | This respects the no-UI-kit constraint and prevents a redesign from creating a second component architecture. |
| D-12 | Require accessibility, edge-to-edge, and device verification before release. | Binding for implementation | The redesign affects contrast, typography, insets, focus, and layout. Screenshot/device checks must cover dark/light, 200% text, IME, narrow/wide windows, and long content. |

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

- Current raw palette and semantic values are violet-led, with cool grey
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
