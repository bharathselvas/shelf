# Shelf design rules

- The approved current UI is documented in `docs/design/shelf-ui-baseline.md`.
  Do not alter screens, navigation, hierarchy, tokens, or components unless a
  task explicitly approves the redesign/specification.
- For approved visual work, use the proposed design foundation in
  `docs/design/shelf-design-system.md` and record material choices in
  `docs/design/design-decisions.md`; keep observed facts separate from
  proposals.
- Keep style decisions semantic and centralized: feature widgets use
  `context.c` / `Theme.of(context)`, `AppTextStyles`, and
  `AppSpacing` / `AppRadii`; never raw colours, spacing, radii, or
  brightness branches.
- Preserve `ThemeData`, `ColorScheme`, and `ShelfColors` ThemeExtension; do
  not add a UI kit or redesign app/state/domain/data architecture for UI work.
- Keep Material 3 and Android behavior: back navigation, ripples, semantics,
  keyboard/focus support, 48dp targets, and system/IME insets.
- Dark mode is a separately designed semantic surface system. Check contrast,
  states, charts, icons, sheets, and text in both brightnesses; never rely on
  colour alone.
- Reading content, forms, repeated rows, and analytics remain opaque.
  Translucency/blur requires explicit approval, an opaque fallback, contrast
  checks, and representative-device performance verification.
- Support long content, 200% text scale, keyboard-open forms, narrow and wide
  windows. Reflow or simplify; never shrink text to force a fit.
- Preserve loading/error/retry truthfulness and destructive confirmation copy.
  A failed read is never shown as zero.
- Before completing approved UI work, run the design checklist, relevant tests,
  analyzer, formatter, and actual light/dark visual checks. Do not claim visual
  verification that was not performed.
