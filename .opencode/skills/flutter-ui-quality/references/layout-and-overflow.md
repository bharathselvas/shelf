# Layout constraints and overflow prevention

Official sources:

- <https://docs.flutter.dev/ui>
- <https://docs.flutter.dev/ui/adaptive-responsive>
- <https://m3.material.io/>

Flutter's own documentation notes that a `RenderFlex` overflow is the single
most common layout bug, and that most of them are constraints problems, not
arithmetic problems.

---

## The rules that actually prevent overflow

**Official:**

- A `Column`/`Row` inside a scrolling parent must be unbounded in the scroll
  direction. Putting a `Column` directly in a `SingleChildScrollView` is fine;
  putting a `Column` of unbounded height inside a fixed-height `Column` is not.
- `Expanded` and `Flexible` only work inside a `Flex` parent.
- `Row`/`Column` throw if children do not fit. Use `Expanded`, `Flexible`,
  `Flexible(fit: FlexFit.loose)`, or wrap in `FittedBox`/`SingleChildScrollView`
  with an explicit direction.
- `Text` needs a bounded width constraint to wrap. Inside a `Row`, either
  constrain it with `Expanded`/`Flexible` or it is laid out unconstrained and
  overflows.

Project-specific:

- Shelf's rows that pair a label with a right-aligned value use
  `MainAxisAlignment.spaceBetween` inside a parent that applies
  `AppSpacing.screenPadding`. **When you add a label/value row, apply
  `screenPadding` in the same place the surrounding section applies it.** The
  Settings `ABOUT` block was the one place that did not, and its values were
  clipped at the screen edge (see baseline §9.4). The regression test asserts
  the exact inset, not merely "inside the screen" — an unpadded row still ends
  exactly at the right edge and would pass a weaker check.

## Text scaling and large fonts

**Official:** Android users can set a font scale up to 200%+; Flutter applies it
via `MediaQuery.textScalerOf(context)`. Layouts that hard-code heights for text
break at large scales.

Project specifics:

- Do not wrap app text in `FittedBox` or set a fixed `height` on a container
  that holds only text. Let it grow.
- Shelf's analytics OVERVIEW row is known to be tight at default scale
  (baseline §9.5). Treat it as a known constraint, not a precedent.

## Sheets and keyboards

**Official:** a modal sheet with a text field needs to respond to the IME inset,
and must remain scrollable if the content exceeds the remaining height.

Project specifics: see `android-conventions.md` § Keyboard and IME. Reuse the
existing `MediaQuery.viewInsetsOf(context).bottom` pattern.

## Scrollables and lists

**Official:**

- Use `ListView.builder` / `GridView.builder` for long or unbounded collections
  so children are built lazily.
- Provide a bounded `cacheExtent` deliberately for very long lists.
- `shrinkWrap: true` inside another scroll view forces layout of all children —
  avoid nesting.

Project specifics:

- `ShelfScreen` builds a book grid plus a tab bar plus stat tiles. If you add a
  section to it, use the existing builders; do not introduce a nested
  scroll view inside the grid.
- Chart widgets under `features/analytics/` are fixed-size custom painters. If a
  chart needs more room, that is a layout change — flag it, do not silently
  resize.

## Responsive behaviour

**Official:** Flutter recommends responsive layouts rather than branching on
screen size; use `LayoutBuilder`, `MediaQuery` constraints, `Wrap`, `FittedBox`,
and flexible children. Adaptive layouts should use window size class
(`MediaQuery.sizeOf(context).width`) rather than raw device models.

Project specifics:

- Shelf is an Android phone app today and has no tablet/foldable-specific
  layouts. Do not add one opportunistically — that is a design change.
- The bottom navigation is a fixed four-tab bar. It is not a
  `NavigationRail`/`NavigationBar` that will adapt on its own.
- Verify any new layout at the smallest supported width and at a large text
  scale before calling it done.

## Verifying layout without a device

Project-specific:

- Widget tests render at a fixed surface. For a layout claim, assert geometry,
  not just presence — `tester.getTopLeft(...)` / `tester.getTopRight(...)` — and
  compare against the expected inset.
- A `Row`/`Column` overflow in a widget test throws during `pumpAndSettle`, so
  the suite will surface it. A test that only asserts a `find.text(...)` exists
  will not catch an overflow that only happens at a different width — set
  `tester.view.physicalSize` when the claim is width-dependent.

## The two rules that keep coming back

Both were found in this project by rendering at 354dp (a real device's width)
at 200% text scale. They generalise to any Flutter app.

- **Never use `FittedBox(fit: BoxFit.scaleDown)` to make text fit.** It hides
  the overflow by shrinking the text below the size the reader asked for, which
  is exactly what the system text-scale setting exists to control. Reflow
  instead: measure the content with `TextPainter` and change the layout.
- **A `Row` of two `Text`s needs *both* sides `Flexible`.** A `Text` will not
  give up its intrinsic width, so two of them in a row overflow as soon as
  either the content or the text scale makes them too wide together. This was
  the most common cause of overflow in this codebase.

## Sweeping for overflow instead of finding them one at a time

`test/narrow_layout_sweep_test.dart` in this repo renders every screen and
sheet at two widths and three text scales — sixty combinations — and fails on
any layout overflow. It is what found most of the defects in the Phase 1 polish
pass.

The shape of it is worth copying: collect the surfaces, loop over the widths
and scales, and capture `FlutterError.onError` so the failure message names
the offending widget.

```dart
final overflows = <FlutterErrorDetails>[];
final previous = FlutterError.onError;
FlutterError.onError = overflows.add;
await tester.pumpWidget(...);
await tester.pumpAndSettle();
FlutterError.onError = previous;
expect(overflows.where((d) => '${d.exception}'.contains('overflowed')), isEmpty);
```

Note that `tester.takeException()` swallows the details of *which* widget
overflowed — capture the handler instead if the message is to be useful.