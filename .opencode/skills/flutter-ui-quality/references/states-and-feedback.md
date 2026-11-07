# States, feedback, forms, and destructive actions

Official sources:

- <https://docs.flutter.dev/ui>
- <https://m3.material.io/>

---

## The four states

Every data-backed surface should be able to show:

1. **Loading** — a progress indicator, and an honest label if the wait is long.
2. **Empty** — explains what would go here and how to get started. Distinct
   wording from error.
3. **Error** — says what failed and offers a way to retry.
4. **Success** — the data.

**Official:** an empty state and an error state are different things and should
not share copy. A blank screen is never one of the four.

Project specifics:

- **A failed read is never rendered as a zero.** `LoadFailure`
  (`lib/features/shared/presentation/widgets/load_failure.dart`) is the single
  shared surface for this, and it requires a real `onRetry` that re-runs the
  exact failed query. "0 sessions", "No goals set yet", and "0 day streak" are
  confident claims about the reader's data and are all wrong when the database
  could not be read.
- Use `LoadFailure(message: ..., onRetry: ...)`. Do not re-create a private
  failure panel per screen — that is exactly the drift the shared widget
  replaced.
- `_AboutRows` in Settings distinguishes loading / failed / loaded explicitly
  (`'…'`, `'Could not read'`, the count). Copy that shape when you add stats.

## Duplicate and stale actions

**Official:** disable or guard actions that cannot succeed. Avoid allowing a
user to submit the same work twice.

Project specifics:

- `ShelfState` enforces transition legality and returns `false` + sets
  `lastError` for unexpected repo failures; it does not throw into the UI. If a
  new action cannot be made invalid by the state layer, the UI must not offer
  it as if it could.
- "Add to Shelf" vs "On shelf" in `SearchSheet` is derived from shared state, so
  it always reflects what is actually on the shelf. Derive action labels from
  state; do not cache them in local state.

## State synchronization

**Official:** rebuild from state; avoid duplicating state in `setState` locals
that can drift from the source of truth.

Project specifics:

- The four root tabs live in an `IndexedStack`, so tab state persists. If you
  add a screen to a tab, make sure it re-reads shared state on the same
  revision tick the others use (the Settings `ABOUT` panel calls `_loadTotals`
  with the shelf revision so counts update without leaving the screen).
- When a write happens, the UI must reflect it without a manual refresh. The
  `_AboutRows` pattern (`_loadTotals(shelf.revision)` during `build`, guarded by
  `_loadedRevision`) is how this app avoids stale stats.

## A reload must not lose the reader's place

**Official:** a screen that reloads should keep the reader where they were.
Losing the scroll position on every filter change makes a screen feel like it
is throwing the reader away.

Project specifics: Shelf's Analytics screen reloads when the month changes,
because the month's days are read from storage for that month specifically.
The scroll offset is captured before the reload and restored after the new
content is laid out, clamped to the new content's maximum extent — the month
grid has a different number of weeks, so the clamp is not optional.

## One screen, one view of the data

**Official:** a screen with two competing views of the same data makes the
reader work out which is authoritative.

Project specifics: the Analytics screen once showed a week-column activity
strip *and* a month calendar. The strip was also broken — it laid out one
cell per day across the whole selected period in a single row, so over two
years it overflowed by hundreds of pixels. Both are now one monthly heatmap.

## Forms and validation

**Official:** validate on the value the user controls, show the error near the
field, and keep the submit action reachable when the keyboard is open.

Project specifics:

- Validation logic lives in `lib/app/state/shelf_validation.dart` (and the
  state layer), not inside widgets. Keep it there.
- Shelf does **not** pre-fill magic defaults for a new review or goal. If you
  add a form field, leave it empty rather than inventing a plausible value.
- Editors that need page context must receive `totalPages` explicitly — the
  note and quote editors take it as a parameter for this reason. Do not
  recompute or hard-code it.
- Invalid input (e.g. a rating out of range) must produce a specific message,
  not a silent clamp. Silent clamping is what made this app's original rating
  behaviour wrong.

## Destructive actions

**Official:** confirm before irreversible actions, and let the user cancel
without penalty.

Project specifics:

- **Confirm, and state the cost.** `ShelfScreen._confirmRemove` reads the
  session count *before* opening the dialog so the copy can say exactly what
  will be lost (`shelf_screen.dart:340-378`). Reuse that shape.
- Import replaces everything stored; it is gated behind a confirmation that
  enumerates what will be replaced. Keep that enumeration accurate.
- After a destructive action, a specific confirmation snackbar is shown (see
  `BookDetailScreen._confirmDeleteContent`). A generic "Done" is not the pattern.
- Do not make a destructive action reachable by a single accidental swipe.
  This app does not use swipe-to-delete.