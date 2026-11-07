# Architecture boundaries: UI, state, repository, persistence

Official sources:

- <https://docs.flutter.dev/ui>
- <https://docs.flutter.dev/ui/adaptive-responsive>

Project specifics. These mirror `feedback.md` § 4 ("Architecture — do not
redesign") and the existing folder layout.

---

## The dependency direction

```text
features/**/presentation  →  app/state (ShelfState, ChangeNotifier)  →  domain/repositories
                                                                      ↑ implemented by
                                                            data/local, data/google_books
```

Dependencies point **inward**. The presentation layer knows about `ShelfState` and domain models. Reader data
comes from SQLite; Google Books is used only for public book discovery.

---

## What belongs where

**`lib/domain/` — pure Dart, zero Flutter imports** (enforced by grep). Models
and repository contracts only. Invariants live on the model (e.g. `ShelfBook`
clamps `0..totalPages`, snaps finish to 100%, is zero-page safe). `Book` is
immutable.

**`lib/data/` — persistence and I/O.** Repositories implement the domain
contracts and are `Future`-shaped. SQLite repositories compute aggregates as SQL
(`GROUP BY`) rather than loading into Dart to sum. Raw SQLite rows never escape
`lib/data/local/`. Note the tolerant row reader: a row SQLite returns with an
unexpected storage class or unparseable timestamp is skipped rather than thrown,
so one bad row cannot take down a whole screen.

**`lib/app/state/` — application state and coordination.** `ShelfState`
(`ChangeNotifier`) enforces transition legality. Unexpected repository errors
become `false` + `lastError`; **state never throws into the UI**. Coordination
logic is split into focused coordinators (`session_coordinator.dart`,
`goal_coordinator.dart`, `book_content_coordinator.dart`) hosted by
`shelf_coordinator_host.dart`, with `ShelfState` as the public API.

**`lib/features/**/presentation/` — widgets and screens only.** A widget reads
state and renders it, and calls state methods. It does not open a database, does
not call `http`, does not decide business rules, and does not contain its own
copy of formatting/theming logic — those come from `core/theme` and
`core/constants`.

---

## Rules that protect these boundaries

- **No direct SQLite imports under `lib/features/`.** Grep for it; this is
  checked.
- **Reader data is local-only.** Do not add account, cloud storage, or sync
  paths without an explicit product decision.
- **No state-management package.** No Riverpod, Bloc, GetIt, Freezed.
- **`ShelfApp.state` is required** — there is no hidden mock fallback. Tests use
  `test/test_state.dart`.

## Do not redesign

`feedback.md` § 4 and `README.md` both state the architecture is fixed. This
task (UI quality knowledge base) does **not** change architecture, schemas,
repositories, or state management. If a UI task seems to require one of those,
stop and raise it — that is a larger change than the UI brief implies, and it
needs its own authorization.