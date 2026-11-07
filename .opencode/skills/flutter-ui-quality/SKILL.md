---
name: flutter-ui-quality
description: Review and implement Flutter UI work against Android quality, accessibility, layout, state-feedback, and architecture conventions. Use when building or changing screens, widgets, forms, charts, navigation, or empty/loading/error states in Flutter, and when asked about overflow, touch targets, text scaling, semantics, contrast, keyboard or back behaviour, state sync, or destructive actions. Enforces the Shelf UI freeze — match the approved design; stop and ask before introducing a new visual pattern.
compatibility: opencode
metadata:
  project: shelf
  scope: ui-only
  opencode/slash: "true"
---

# Flutter UI quality

Guidance for working on Shelf's UI **without redesigning it**. Shelf's UI is
approved. This skill exists to make good Flutter UI the default, and to make
unapproved visual change impossible to do by accident.

## The one rule that outranks everything here

**Do not change screen layouts, navigation, spacing, typography, colours,
themes, card structure, or visual hierarchy without explicit authorization.**

If a feature needs a visual element that no existing pattern can carry:

1. Stop.
2. Say what is missing and why no existing pattern fits.
3. Ask before designing it.

This is not a style preference. Shelf's UI was reviewed and accepted; silent
"improvements" to it are regressions, even when well meant.

## Start here

Read `docs/design/shelf-ui-baseline.md` before touching UI in this repo. It
records the approved screens, tokens, spacing scale, components, and
interaction patterns as they actually exist, plus verified gaps. Match it.

Use `docs/design/android-quality-checklist.md` as the pre-review gate.

## How this skill is organised

Each reference file below covers one area. Load only what the task needs.

| Reference | Covers |
| --- | --- |
| `references/android-conventions.md` | Android interaction: touch targets, system back, keyboard/IME, ripple, haptics, edge-to-edge |
| `references/layout-and-overflow.md` | Constraints, unbounded height, flex overflow, scrollables, GridView, sheets |
| `references/accessibility.md` | Semantics, scalable text, contrast, focus order |
| `references/states-and-feedback.md` | Loading / empty / error / success, forms, validation, destructive actions, state sync |
| `references/architecture-boundaries.md` | UI vs state vs repository vs persistence; what belongs in which layer |
| `references/verification.md` | Performance, screenshot comparison, visual regression, evidence |

Two rules govern the references:

- **Official Flutter and Material guidance is marked `Official:`** and links to
  the source. Do not restate it as project law.
- **Everything else is project-specific** and cites the file that proves it.

Do not paste third-party documentation into this repo. Link to it.

## Applying this to a change

Before writing code:

1. Read `docs/design/shelf-ui-baseline.md` for the area you are in.
2. Find the existing component that already does this thing. Reuse beats new.
   If none fits, that is the stop-and-ask case above.
3. Check which of the six reference areas the change touches.

While writing:

4. Colour from `context.c.*` roles, never from `AppColors.*` directly.
5. Text from `AppTextStyles.*`, and add no colour to a style.
6. Space from `AppSpacing.*` / `AppRadii.*`. No raw literals for padding or radius.
7. Never render a failed read as a zero. Use `LoadFailure` with a real `onRetry`.
8. Confirm before destructive actions, and state the cost in the copy.

Before calling it done:

9. `flutter analyze` clean.
10. `flutter test` — the full suite must stay green.
11. Walk `docs/design/android-quality-checklist.md` for the screens you touched.
12. `dart format` the files you changed.

## Project-specific conventions worth knowing up front

These are Shelf rules, evidenced in the baseline doc:

- **Theme-agnostic colour only.** `AppColors` is the raw palette and is
  unreadable on a dark scaffold; widgets take roles from `ShelfColors`.
- **Typography carries no colour**, and leaves `color` unset so it inherits.
- **Inter only, weights 400/500/600/700.** Bundled as an asset; any other weight
  silently falls back.
- **A failed read is never a zero.** `LoadFailure` is the single shared surface.
- **Destructive copy states the cost**, e.g. how many sessions will be lost.
- **`ShelfState` never throws into the UI.** Repos return `Future` and set
  `lastError`; the UI renders state.

## Working on another Flutter project

Sections 1–10 of the task brief are general Flutter practice and apply
anywhere. Skip the project-specific half: read this repo's
`docs/design/shelf-ui-baseline.md` and `docs/design/android-quality-checklist.md`
first, and treat the Shelf conventions above as scoped to Shelf.