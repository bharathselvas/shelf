# Shelf design references

**Purpose:** a traceable research record for the proposed Shelf visual redesign.
It separates source guidance from the product decisions it informs. It does not
authorize implementation or replace the approved [UI baseline](shelf-ui-baseline.md).

## Product context

Shelf is an Android-first, local-first reading tracker. The redesign brief calls
for a hybrid Apple-inspired, editorial-minimal interface with warm neutrals, a
muted botanical green accent, deliberate whitespace, adaptive light/dark
appearance, and restrained translucency. The result must remain an Android app,
not an iOS imitation.

## Sources and useful principles

| Source | Useful principle | Application to Shelf |
| --- | --- | --- |
| [Apple HIG foundations](https://developer.apple.com/design/human-interface-guidelines/foundations) | Build hierarchy around clarity, deference to content, and depth that explains relationships. | Let book, reading progress, and reader-entered content lead. Use depth only for temporary foreground layers. |
| [Flutter themes](https://docs.flutter.dev/cookbook/design/themes) | Use app themes for shared colour and type, with local overrides only where necessary. | Retain `ThemeData`, `ColorScheme`, `TextTheme`, and `ShelfColors` rather than styling screens with literals. |
| [Flutter adaptive and responsive design](https://docs.flutter.dev/ui/adaptive-responsive) | Responsive design fits a layout into space; adaptive design selects a layout that remains usable in that space. | Set content-led width tiers, reflow controls, and later introduce a wide layout for shelf/detail work. |
| [Material Design 3](https://m3.material.io/) | Use an accessible component foundation, stateful controls, and platform-appropriate interaction. | Keep Material semantics, Android back behavior, focus, ripples, and familiar controls under the custom visual language. |
| [Android edge-to-edge](https://developer.android.com/design/ui/mobile/guides/layout-and-content/edge-to-edge) | Backgrounds can extend under system bars; tappable/critical content must respect insets and gesture areas. | Make system-bar treatment an explicit implementation phase; do not place controls under cutouts or system gestures. |
| APP-DESIGN-PLAYBOOK — `principles/apple-inspired-principles.md` | Clarity, content-first hierarchy, visual restraint, and purposeful layering matter more than copied platform chrome. | Use whitespace and type hierarchy before surfaces or effects; retain Android navigation patterns. |
| APP-DESIGN-PLAYBOOK — `principles/liquid-glass-and-translucency.md` | Glass is appropriate only when a surface truly floats over changing content; it is poor for dense text, forms, repeated rows, and charts. | Limit translucency to an approved floating navigation treatment or temporary overlay. Reading content and analytics stay opaque. |
| APP-DESIGN-PLAYBOOK — `principles/typography-color-motion.md` | Small intentional type/colour systems, designed dark mode, purposeful motion, and no text shrinking. | Add a display face only for editorial hierarchy, preserve Inter for UI/body, and use semantic tokens in both themes. |
| APP-DESIGN-PLAYBOOK — `platforms/flutter-android.md` and `platforms/android-and-cross-platform.md` | Prefer Flutter theme primitives; retain Android interaction, accessibility, and performance. | Extend the existing theme architecture; avoid a custom UI kit and test any blur on real Android hardware. |

## Visual inspiration, translated for Shelf

The intended character is closer to a calm reading journal than a dashboard:
quiet paper-like fields, editorial display moments for titles and milestones,
and a single leaf-green action colour. Apple inspiration is therefore applied as
**clarity, material restraint, and spatial layering**, not as copied iOS
controls, SF Symbols, or iOS navigation chrome. Material 3 remains the
interaction base; Shelf's own tokens supply its visual identity.

The botanical accent is deliberately low-chroma. It should identify primary
actions, selection, progress, and positive reading state—not flood cards,
charts, or every icon. Warm neutrals create the reading atmosphere; they are
not a substitute for contrast. Translucency, if approved, is limited to one
floating chrome surface with an opaque fallback.

## Evidence and limits

External guidance above is advisory. Product-specific requirements are stated
in [design decisions](design-decisions.md), and current facts are recorded in
the [UI baseline](shelf-ui-baseline.md). No reference supplied a Shelf brand,
licensed typeface, screenshots, or a Figma specification; those are open
approval items rather than facts.
