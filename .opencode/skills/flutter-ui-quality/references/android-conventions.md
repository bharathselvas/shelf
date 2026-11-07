# Android interaction conventions

Official sources for anything marked `Official:`:

- <https://docs.flutter.dev/ui>
- <https://docs.flutter.dev/ui/adaptive-responsive>
- <https://docs.flutter.dev/ui/accessibility>
- <https://m3.material.io/>

Everything else in this file is project-specific.

---

## Touch targets

**Official:** Material and Android both specify a minimum comfortable touch
target of 48×48 logical pixels. Flutter's `MaterialTapTargetSize` exists to keep
tap targets at that size even when the visual box is smaller.

Project specifics:

- Shelf sets exactly **one** explicit `minimumSize`
  (`sign_in_screen.dart:101`, a full-width sign-in button). Everything else
  relies on Material defaults. When adding a control that is visually smaller
  than 48dp — an icon button inside a card, a dense chart target — set the
  minimum explicitly rather than trusting the default to be generous.
- The bottom navigation renders **icons with no visible text labels by design**.
  Labels are exposed via the semantic label instead (`main.dart:584-589`). Any
  change to that bar must keep the label available to screen readers and keep
  the tappable area at full tab width.
- If you need a control to be visually small but comfortably tappable, use a
  transparent `Material`/`InkWell` wrapper or `MaterialTapTargetSize.padded`
  rather than shrinking the icon.

## System back

**Official:** Android's back gesture/button must dismiss the top-most transient
surface first — dialog, then bottom sheet, then navigate up the route stack.
Flutter's `Navigator` handles this by default; custom surfaces that draw their
own overlay must not intercept it.

Project specifics:

- Shelf pushes ordinary routes (`Navigator.push`) for Settings, Reading History,
  Goals and Book Detail. Do not hand-roll a back stack.
- Sheets (`SearchSheet`, editors) use the standard modal route, so back
  dismisses them. Confirm before introducing a custom overlay that traps back.
- After `await`ing a dialog result, re-check `mounted` before calling `setState`
  — `ShelfScreen` does this at `shelf_screen.dart:318`.

## Keyboard and IME

**Official:** when a text field gains focus the IME covers part of the window.
Read the inset and pad or scroll so the focused field stays visible. Flutter
exposes it as `MediaQuery.viewInsetsOf(context).bottom`.

Project specifics:

- Shelf's established pattern is
  `padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom)`.
  It appears in `search_sheet.dart:182`, `book_detail_screen.dart:496,537`,
  `book_content_editor.dart:107,274,370`, `profile_screen.dart:253`, and
  `reading_history_screen.dart:223`.
- **Reuse this, do not invent a second approach** in a new sheet.
- Editors with multiple fields should be scrollable in addition to
  bottom-padded; a single pad does not save a tall form.
- Closing the keyboard is the user's action, not an automatic side effect of
  navigation. Do not call `FocusManager` unfocus on save.

## Edge-to-edge and system bars

**Official:** on Android 15+ apps are drawn edge-to-edge by default; content
must account for insets. Flutter exposes these via `MediaQuery.paddingOf` /
`MediaQuery.viewPaddingOf` and `Scaffold`'s `SafeArea`.

Project specifics:

- Shelf's top-level shells wrap content in `SafeArea` (`main.dart:40`).
- `ShelfApp` and the startup/failure apps each supply their own `MaterialApp`;
  if you add an entry point, decide deliberately whether it needs a `SafeArea`
  and a themed scaffold rather than inheriting one by accident.
- The custom bottom nav does not draw its own inset handling; keep
  `bottomNavHeight` (`AppSpacing.bottomNavHeight = 64`) in sync with the widget
  it documents.

## Ripple, feedback, haptics

**Official:** Material surfaces use `InkWell`/`InkResponse` so the ripple renders
through the material ancestor. A `GestureDetector` gives no ripple.

Project specifics:

- Prefer the existing Material button and tile widgets over raw
  `GestureDetector`. Only one `minimumSize` exists in the app because the rest
  of the controls are standard Material components being restyled, not replaced.
- The app does not currently use `HapticFeedback`. Adding it is a behaviour
  change, not a UI-frozen change, but say so in your summary rather than adding
  it silently.

## Gestures

**Official:** Android system gestures (back, home, recents) come from the edges.
Avoid placing custom horizontal swipe gestures near the screen edges without
checking them against the system insets.

Project specifics:

- Shelf uses `Dismissible`-style removal only behind an explicit confirm flow
  (`ShelfScreen._confirmRemove`). Keep the confirm step; swipe-to-delete alone
  is not this app's pattern and risks accidental data loss.