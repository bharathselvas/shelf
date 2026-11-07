# Accessibility and scalable text

Official sources:

- <https://docs.flutter.dev/ui/accessibility>
- <https://m3.material.io/>

---

## Semantics

**Official:** Flutter builds a semantics tree from the widget tree. Anything
visual must be reachable by a screen reader, which usually means an explicit
`Semantics` wrapper, a `label`, and correct grouping. Interactive elements need
an on-screen affordance *or* a semantic label that explains them.

Project specifics:

- `Semantics` currently appears in 15 files. The bottom nav is the reference
  implementation: it renders **icons with no visible text labels by design**,
  and exposes the label through the semantic label instead
  (`main.dart:584-589`). That is the pattern for icon-only controls here.
- `LoadFailure` wraps its content in `Semantics` specifically because two of the
  three private copies it replaced had lost their label. Any new shared
  failure/empty surface needs semantics from the first version.
- An icon-only button with no tooltip and no semantic label is a defect, not a
  style choice.

## Scalable text

**Official:** respect `MediaQuery.textScalerOf(context)`. Do not clamp, hard-code
heights around text, or use `FittedBox` to force text to fit. Test at least
200% scale.

Project specifics:

- Shelf defines its own `AppTextStyles` rather than relying only on
  `TextTheme`. These use explicit `fontSize` values with Inter. They still
  scale with the platform text scale — do not "fix" overflow by pinning a
  `fontSize` or wrapping in `FittedBox`.
- When adding text to an existing fixed-height container, verify at large scale
  before merging.

## Contrast

**Official:** WCAG AA requires 4.5:1 for normal text and 3:1 for large text
(18pt/24px regular, or 14pt/18.66px bold) and for meaningful UI components.

Project specifics:

- Always take colour from `ShelfColors` roles (`context.c.ink`,
  `inkSecondary`, `inkTertiary`, `onPrimary`, `onPrimaryContainer`, …) rather
  than `AppColors`. `AppColors.textPrimary` is a dark ink that fails on a dark
  scaffold; this was a real past bug in this codebase.
- `onPrimaryContainerMuted` exists because `inkSecondary` measured **4.19:1** on
  the light `primaryContainer` — below the 4.5:1 floor. Do not substitute
  `inkSecondary` for it.
- When you introduce a new colour pairing, measure it or justify it. Do not
  assume it passes because it "looks fine" in one brightness.

## Focus and traversal

**Official:** focus order follows the widget tree; custom traversals should be
explicit. Interactive elements should be reachable and the focus visible.

Project specifics:

- Shelf does not currently implement custom focus traversal. If you add
  keyboard/focus-heavy behaviour, keep default traversal order (which matches
  reading order) rather than inventing a custom one.

## Accessibility in this repo's test surface

- `theme_and_profile_ui_test.dart` and `prototype_flow_test.dart` are where
  accessibility-adjacent assertions currently live. Add new ones there rather
  than creating a parallel file, so the surface stays findable.
- Widget tests can assert semantics via
  `tester.getSemantics(finder)` / `SemanticsHandle`. Prefer that over eyeballing
  a screenshot.