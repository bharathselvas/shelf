# Shelf design system — approved foundation

**Status: superseded in direction on 2026-12-11.** The owner authorized an
**iOS-style design on every platform, Android included** ("iOS look
everywhere"). Where this document says "distinctly Android" or "do not copy
iOS", the 2026-12-11 direction wins; the token *layering* below still holds.
Prior screen facts remain in [shelf-ui-baseline.md](shelf-ui-baseline.md).

## 1. Design intent

Shelf should feel like a first-party iOS reading app: content-first, calm,
legible before decorative, and native in behaviour on every platform. Type,
grouped surfaces and whitespace carry the hierarchy; the tint (Shelf indigo,
`#5B5CE2` / dark `#A5B4FC`) marks what is interactive.

### The iOS conventions Shelf follows

- **Navigation:** a blurred, full-width tab bar (icon over a 10pt label); each
  tab keeps its own navigation stack, so the bar stays visible on pushed pages.
  Re-tapping the active tab pops to root, then scrolls to top. Pages push with
  the Cupertino slide and support the edge swipe back.
- **Titles:** collapsing Large Titles (`ShelfSliverNavBar`,
  `ShelfLargeTitlePage`); bar buttons in the tint colour. Bar text scale is
  capped at 1.25× because the bar's height is fixed; content scales freely.
- **Lists and settings:** inset-grouped sections (`ShelfGroupedSection`,
  `ShelfGroupedRow`) on the grouped background; separated by fill, not
  outlines.
- **Choices:** `ShelfSegmented` (a sliding segmented control that falls back to
  wrapping pills when a label would be cut); `showShelfActions` /
  `ShelfMoreButton` (action sheets) instead of popup menus;
  `showShelfDatePicker` (wheel pickers); `showShelfConfirm` (alerts, Cancel
  bold, destructive red, cost stated).
- **Gestures:** long-press a cover for its actions; swipe left to delete a
  session. Every gesture-only action is also a named accessibility custom
  action.
- **Icons:** `AppIcons`, SF Symbol names mapped to `CupertinoIcons`. Features
  never name an icon font directly.
- **Type:** the iOS Dynamic Type ramp (`AppTextStyles`); SF on iOS, bundled
  Inter elsewhere (SF cannot be redistributed for Android).
- **Feel:** bouncing scroll, no ink splash, `Haptics` (selection on segment
  changes, success on finishing a book), Hero covers from the shelf into Book
  Detail. Reduce Motion disables the Hero flight.

### Non-goals

- Do not use blur or translucency on book metadata, forms, list rows, charts,
  reading notes, or other dense content (bars and the tab bar only; opaque in
  high contrast).
- Do not make every group a bordered card or use green as decoration.
- Do not replace the current state/domain/repository architecture or add a
  third-party UI kit. Flutter's own `cupertino` library is part of the SDK and
  is the basis of the primitives above.

## 2. Token architecture

Keep the existing layering, with values retuned in one migration:

```text
AppColors (private raw primitives)
        ↓
ShelfColors ThemeExtension + ColorScheme (public semantic roles)
        ↓
AppTheme component themes + AppTextStyles + AppSpacing/AppRadii
        ↓
feature widgets use context.c / Theme.of(context), never raw values
```

`AppColors` remains private to the theme layer. Feature widgets must use
semantic roles (`context.c.ink`, `context.c.surfaceRaised`, and so on), not a
hex value, opacity, or a brightness branch. Existing `ShelfColors` should be
expanded/mapped in one change rather than replaced by a parallel system.

## 3. Colour tokens

The following opaque base values are the source of truth. Their role, not their
hex value, is the contract. Run contrast tests for every text/on-surface and
state pair; do not infer pass/fail from appearance alone.

| Role | Light | Dark | Use |
| --- | --- | --- | --- |
| `surfaceCanvas` | `#F7F5F0` | `#171B17` | Scaffold and page field |
| `surface` | `#FFFEFA` | `#1E241E` | Primary readable content surface |
| `surfaceRaised` | `#FFFFFF` | `#252C25` | Dialogs, elevated cards, selected sheet content |
| `surfaceMuted` | `#F0EEE7` | `#2C342C` | Inputs, segmented tracks, quiet metadata groups |
| `surfaceTinted` | `#E7F0E5` | `#294634` | Low-emphasis selected/affirmative container |
| `ink` | `#21261F` | `#E7EAE3` | Primary text and icons |
| `inkSecondary` | `#586156` | `#C0C7BD` | Supporting text |
| `inkTertiary` | `#747C72` | `#929A91` | Hints and inactive metadata |
| `outline` | `#D8D7CE` | `#3A433A` | Boundaries and inactive control outlines |
| `divider` | `#E6E4DC` | `#313A31` | Quiet structural separation |
| `accent` | `#3F6B52` | `#9CC6A5` | Primary action, selection, progress |
| `onAccent` | `#FFFFFF` | `#152118` | Content on solid accent |
| `accentContainer` | `#DDEBDC` | `#294634` | Selected and quiet primary contexts |
| `onAccentContainer` | `#254733` | `#C5EBCB` | Text/icons on accent container |
| `success` / `successContainer` | `#3E7654` / `#E1F1E4` | `#91D4A0` / `#254832` | Completion and positive progress |
| `warning` / `warningContainer` | `#8A5A16` / `#FFF0D5` | `#F1C77A` / `#4A391F` | Caution; never status-only communication |
| `danger` / `dangerContainer` | `#B3261E` / `#FCE8E6` | `#FFB4AB` / `#5C201B` | Destructive/error states |
| `focusRing` | `#245A3B` | `#B3DEBA` | Keyboard/pointer focus, distinct from selection |

### Status, data, and translucency

Reading status is conveyed by label/icon plus colour: `want` uses the warning
pair, `reading` uses the accent pair, and `finished` uses the success pair.
Charts need a separately tested, colour-blind-distinguishable categorical set
and a text/table equivalent; status colours are not chart-series colours.

`surfaceFloating` is not a universal card token. If approved after prototype
and device testing, it is `surfaceRaised` composited at 88% (light) / 92%
(dark), with a 1dp `outline` edge and an opaque `surfaceRaised` fallback. Blur
is optional, bounded to that surface, and must be omitted when it harms
contrast or scrolling performance.

## 4. Typography

Use two roles, not arbitrary per-screen fonts:

| Role | Proposed family | Weights | Purpose |
| --- | --- | --- | --- |
| `ui` | Inter (existing bundled family) | 400, 500, 600, 700 | Screen titles, body, controls, metrics, labels, metadata |

Inter is the approved and only implementation typeface. Editorial quality comes
from a disciplined hierarchy, weight, line-height, cover imagery, and
whitespace—not a second font. Source Serif 4 remains an unapproved future
exploration and must not be bundled or fetched without explicit approval.

| Token | Family | Size / line height | Weight | Use |
| --- | --- | --- | --- | --- |
| `display` | ui | 34 / 40 | 700 | One page-level title or key milestone |
| `headline` | ui | 26 / 32 | 700 | Section-leading book/title moments |
| `title` | ui | 20 / 26 | 600 | Card/group title |
| `titleSmall` | ui | 16 / 22 | 600 | Rows, dialogs, compact sections |
| `body` | ui | 16 / 25 | 400 | Primary prose and reader input |
| `bodySmall` | ui | 14 / 21 | 400 | Supporting copy and metadata |
| `label` | ui | 14 / 18 | 600 | Buttons, tabs, controls |
| `overline` | ui | 12 / 16 | 600, +0.8 tracking | Quiet section context; use sparingly |
| `metric` | ui | 24 / 28 | 600 | Short numeric values; enable tabular figures where aligned |

Styles contain no colour. Text must reflow; never reduce its font size with
`FittedBox` or fixed-height containers. Editorial display text is limited to
one or two lines with a deliberate wrap/overflow rule; body text has no
artificial line clamp where it contains reader content.

## 5. Space, shape, and depth

Base spacing remains a 4dp rhythm to preserve migration simplicity:

| Token | Value | Typical use |
| --- | ---: | --- |
| `space1` | 4 | icon-to-label or tight internal gap |
| `space2` | 8 | compact control/internal gap |
| `space3` | 12 | related content gap |
| `space4` | 16 | default component padding |
| `space5` | 24 | group separation |
| `space6` | 32 | section separation |
| `space7` | 48 | major page separation only |

Use 20dp horizontal page padding on compact widths and 32dp on medium/wide
layouts; constrain reading-oriented content to a 680dp max measure. Proposed
shape tokens: `radiusSmall` 8, `radiusMedium` 14, `radiusLarge` 20, and `pill`
999. Use medium for controls/rows, large for sheets/dialogs, and pill only for
compact status/filter controls.

Depth has three levels: canvas (no border), grouped surface (muted fill or
quiet 1dp outline), and raised temporary surface (raised fill plus a modest
shadow). A shadow and a heavy border must not both be used to make ordinary
cards prominent.

## 6. Reusable Flutter component guidance

Future implementation should theme Material controls first, then extract a
Shelf widget only when its visual semantics and behavior repeat.

| Pattern | Rules |
| --- | --- |
| Page scaffold | Canvas fills the viewport; content is safely inset. Give each page one clear primary purpose and a max-width wrapper on wide windows. |
| App/top bar | Prefer a quiet, content-led title treatment. Use edge-to-edge background only after inset behavior is verified. |
| Bottom navigation | Keep current Android-bottom-navigation behavior on compact widths. A future wide mode may use a rail; preserve destination labels/semantics and tab state. |
| Cards and groups | Use a surface only to group related information or enable interaction. Do not wrap every list row in a card. |
| Book cover | Preserve real cover prominence and a deterministic accessible fallback. Do not place essential text over uncontrolled cover art. |
| Buttons | One primary solid-accent action per context; secondary actions outlined/textual. Minimum target is 48×48dp, including icon-only controls. |
| Inputs | `surfaceMuted` fill, persistent label where context can be lost, visible focus ring, supporting/error text, and keyboard-safe sheets. |
| Chips/tabs/status | Labels remain explicit; selected state combines accent/container, text/icon, and semantics—never colour alone. |
| Lists | Favor calm dividers/whitespace, aligned metadata, and stable leading/trailing actions. Long titles wrap or receive a documented ellipsis policy. |
| Sheets/dialogs | Opaque by default, accessible title and dismissal, focus-safe, IME-aware. Use the floating token only for a specifically approved overlay. |
| Progress/charts | Pair visual signals with text values, legends, and accessible summaries. Preserve the existing data truthfulness rule: a load failure is never a zero. |
| Feedback | Retain loading → error → retry → success and destructive confirmation with the reader's actual cost. |

## 7. Accessibility and responsive requirements

These are release gates for the redesign, not optional polish:

- Text: support 200% text scale without clipping, overlap, or font shrinking;
  test long book titles, authors, notes, localization expansion, and empty data.
- Contrast: target WCAG AA 4.5:1 for normal text and 3:1 for large text and
  non-text controls; verify each light/dark state and translucent fallback.
- Semantics: every icon-only action has a name; selected, disabled, progress,
  error, and chart information are exposed without colour or vision alone.
- Input: 48×48dp touch targets; visible keyboard focus and logical tab order
  for hardware keyboards/pointers; no focus hidden behind sheets or IME.
- Motion: short, interruptible, task-explaining motion only; provide a
  reduced-motion path and never animate decoration continuously.
- Insets: backgrounds/scrolling content may draw edge-to-edge, but tappable
  controls, text, and cutout-sensitive content must honor system/gesture/IME
  insets.
- Width tiers: compact `<600dp`, medium `600–839dp`, expanded `≥840dp`, based
  on actual available window width—not device names. At every tier, constrain
  readable columns rather than stretching them.
- Reflow: compact uses one content column and bottom navigation; medium may
  use a 2-column book grid and a navigation rail if testing shows it improves
  reach/use; expanded may use a shelf/list-detail composition only after a
  separate approved navigation design. No wide layout is assumed from a
  stretched phone screen.
- Verification: inspect compact/narrow, typical phone, landscape or split
  window, medium/expanded, keyboard-open forms, light/dark, and 200% text.
  Record actual dimensions and use screenshot tests before changing references.

## 8. Implementation boundary and remaining gates

The approved redesign may change presentation and theme infrastructure only.
Do not change business logic, persistence, domain models, repository contracts,
or the database. Preserve the four root destinations, IndexedStack state, and
pushed-route behavior.

The theme foundation, constrained content framing, and responsive layouts are
implemented in part. Remaining release gates are full-screen review on a
representative Android device in both themes, navigation and interaction
verification, keyboard/system-inset checks, and visual inspection at narrow
and expanded window sizes. Do not claim those checks without performing them.
