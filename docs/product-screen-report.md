# Shelf — Product and Screen Report

**Purpose:** A source-grounded handoff for reviewing Shelf and discussing future
features with another coding assistant. This describes the current Flutter
implementation; it is not a request or authorization to redesign the approved
UI.

**Snapshot:** 5 November 2026. Based on the repository's current routes, screens,
domain models, local repositories, and product documentation. The repository
has uncommitted changes, so verify the current source before making changes.

## 1. Product at a glance

Shelf is an Android-first reading tracker for a reader's personal library. It
tracks books, reading progress, completed reading sessions, goals, and private
book-related notes. It is not an ebook reader: it records reading rather than
displaying book text.

- **Persistence:** SQLite on the device. The current schema is version 6.
- **Accounts and cloud:** No account, sign-in, cloud backend, or sync.
- **Book discovery:** Google Books is an optional online catalogue search.
  Searching sends the query to Google. A selected result is saved locally, and
  the saved library is available offline.
- **Backup and restore:** Settings exports/imports a versioned JSON backup.
  Import replaces the existing data after a preview and confirmation. Backup
  files are plaintext; automatic off-device backup is not provided.
- **Appearance:** Light, dark, and system appearance choices are persisted
  locally.
- **Privacy nuance:** Reader-created records stay in the local database unless
  the reader exports them. Google Books searches are external requests. The
  profile supports an optional avatar URL, which can load an image over the
  network when used.

### Important distinction: progress versus a reading session

These are related but not interchangeable:

- **Book progress** is the saved current page on a shelf entry. The Home page's
  stepper stages a page and commits it with **Log Progress**; the book page can
  change the saved page directly.
- **A reading session** records a start/end time and start/end page. Pages read
  and duration are derived from those values. Sessions drive reading history,
  session-based analytics, activity days, streaks, and page-goal progress.
- A page change alone does not create a session. A reader can also add a
  historical session manually.

## 2. Navigation map

The root screen keeps four tabs alive in an `IndexedStack`; changing tabs
preserves each tab's current state and scroll position. Other screens are
pushed over the root tabs.

| Surface | How to reach it | Main purpose |
|---|---|---|
| Home | Bottom tab | Today's activity, streak, current book, progress and session controls |
| Shelf | Bottom tab | Saved library, local search, filters, sorting, and book discovery |
| Analytics | Bottom tab | Period summaries, charts, activity calendar, per-book statistics |
| Profile | Bottom tab | Local reader identity, all-time dashboard, and navigation to library tools |
| Quotes | Profile → Quotes | Browse, search, favorite, and share locally saved quotes |
| Book details | Tap a book from Home, Shelf, search results, Analytics, or Profile | Progress, sessions, private book content, metadata, and book actions |
| Reading History | Profile → Reading history | Cross-book session list and historical session management |
| Reading Goals | Profile or Settings → Reading goals | Goal creation and derived progress |
| Settings | Profile → Settings | Appearance, goals shortcut, data transfer, and app/data information |

Search, editing, and confirmation surfaces are modal sheets or dialogs rather
than additional navigation destinations. Startup/database failures have
dedicated retryable error screens.

## 3. Screen-by-screen inventory

### 3.1 Home

**Purpose:** Give a quick picture of today's reading and put the current
in-progress book's progress controls in one place.

**What is shown**

- **Today** summary: pages, number of sessions, and recorded reading time.
- **Streak** summary: current streak and, when available, the best streak.
- A banner when a timed reading session is active.
- If there is a current book: cover, title, author, progress bar/label, page
  stepper, **Log Progress**, reading-session controls, and **Book Details**.
- If there is no current book: an honest empty state pointing to the Shelf tab.

**Actions and behavior**

- Tapping the cover or **Book Details** opens the book's detail screen.
- The Home stepper edits a draft page. **Log Progress** writes the change; the
  screen distinguishes an uncommitted draft from saved progress.
- The session panel starts a session or ends the active session. It shows the
  start time, current page, and pages read in the active session. Shelf has one
  active session slot; a session already running for another book prevents
  starting a second one.
- Page values are bounded by zero and the known book length.

**Not present:** A recent-books list, a reading timeline on Home, or an ebook
reader. The top summary is based on sessions; simply changing the current page
does not add to today's session totals.

### 3.2 Shelf

**Purpose:** Manage and browse the saved local library.

**What is shown**

- **YOUR SHELF** header and add-book action.
- A local **Search your shelf** field.
- Counts for total, reading, want-to-read, and finished books.
- A horizontal bookshelf-spine strip when books are saved and the local query
  is empty.
- Four filters: **All**, **Want to Read**, **Reading**, and **Finished**.
- A sort control and a three-column book-cover grid.
- Different empty states distinguish an empty library from no matches for a
  filter or query.

**Local-library search and sort**

- Local search is separate from catalogue search and works over the saved
  library.
- Sort options are Recently Added, Recently Read, Title A–Z, Author A–Z,
  Progress, and Recently Finished.
- Recent-read ordering uses recorded session history; books without a session
  sort after books with a known read date.

**Book-card actions**

- Open details.
- Start reading, finish, or move to Want to Read where applicable.
- Remove a book. The Shelf card flow asks for confirmation and, when it can
  read the history, states how many recorded sessions will also be removed.

**Add-book search sheet**

- Searches Google Books, with a 400 ms typing debounce and immediate submit.
- Results show cover, title, author, and whether the book is already on the
  shelf. A result can be opened or added.
- Loading, no-results, and provider/network error states are distinct; retry
  repeats the failed query.
- This requires internet for discovery, but not for viewing saved books.

**Manual add:** The add-book action offers a private offline form for title,
author, and optional page count as well as Google Books discovery. Locally
created books start in Want to Read and can later be enriched in Book Details.

**Not present:** Reader-defined collections or tags, or bulk library actions.

### 3.3 Analytics

**Purpose:** Summarize actual recorded sessions and the current library. It
does not fill missing data with sample values.

**Period selector:** Today, This Week, This Month, This Year, and All Time. The
period changes the session-derived figures and charts.

**When the selected period has activity**

- **Overview:** pages read, reading time, sessions, and books finished.
- **Reading Pace:** pages/day average and a chart whose buckets adapt to the
  selected period.
- **Reading Activity:** a navigable monthly activity heatmap. Selecting a day
  shows that day's recorded sessions.
- **Pages per Month:** monthly pages chart, showing up to the latest 12 months.
- **Per Book:** books read in the selected period, with pages, duration,
  session count, last-read date, and a link to each book.
- **Average session** and **average pages per active day**.
- **Top Genres:** distribution of the genres present on the saved shelf.
- **Book Lengths:** shelf counts grouped as short (<250 pages), medium
  (250–500), long (>500), and unknown.
- **Personal Records:** available records include busiest day/pages/time,
  most-active weekday, usual reading hour, and longest book.

**When the selected period has no activity**

- Says which selected period has no recorded reading and gives the next step.
- If any session history exists, the monthly heatmap remains available so
  earlier months can still be inspected.
- Failed data loads have an explicit retry state, not a zero-valued report.

**Other behavior:** Pull-to-refresh is supported; changing the calendar month
retains scroll position. The calendar is independent of the selected analytics
period and cannot page into the future.

**Interpretation caution:** Session charts and averages describe logged
sessions, not every page-progress edit. Finished-book counts come from shelf
status and can therefore reflect books finished outside the selected session
window. Genre and book-length charts describe the current shelf.

### 3.4 Profile

**Purpose:** Show the local reader identity and an all-time reading dashboard;
provide entry points to history, goals, and settings. “Profile” does not mean a
cloud account.

**Identity**

- Initials placeholder or optional avatar image, display name, and a local
  “Using Shelf since” year when available.
- The reader can edit their name and avatar URL. A blank name or invalid URL
  is rejected with a visible reason.

**Reading Stats dashboard**

- Books finished, pages read, reading time, and session count.
- Shelf breakdown by finished, reading, and want-to-read.
- Current and longest streak.
- All-time average session duration, average pages/session, and active days.
- Deterministic insights derived from saved data. Examples include pages this
  month, busiest month, streaks, typical session, common reading hour/day,
  most-read author/book, fastest pace, and books finished this year.
- Insights explain when insufficient history exists rather than inventing a
  pattern.

**Navigation rows**

- Currently reading book (only when one exists).
- Reading history.
- Reading goals.
- Settings.
- Local-data/no-account privacy statement.

**Not present:** Social profile, public reviews, followers, account identity,
or sharing.

### 3.5 Book Details

**Purpose:** A workspace for one catalogue/shelf book, its reading state,
session history, and the reader's private material.

**Book summary and status**

- Cover, title, author, genres, and current shelf status.
- Progress indicator for books that are not in Want to Read.
- The primary status action depends on whether the book is on the shelf and
  whether it is Want to Read, Reading, or Finished.
- An overflow menu offers moving to Want to Read (when relevant) and removing
  the book from the shelf.
- For an unsaved Google Books result, the detail route is a preview and offers
  adding it to the shelf.

**Reading controls and statistics**

- Active reading session panel and **Add a past session** for a shelved book.
- Direct current-page stepper for a book marked Reading.
- Book statistics: pages read, total reading time, session count, average
  session duration, and last-read date.
- This book's recorded sessions, with edit/delete actions.

**Private content**

- **Notes:** free text, optional page, add/edit/delete.
- **Bookmarks:** page and optional label; sorted by page; add/remove.
- **Quotes:** reader-entered text and optional page; add/edit/delete.
- **Your Review:** a private 1–5-star rating and optional written review;
  add/edit/remove.
- Content belongs to the local reader; it is not public or aggregated.

**Metadata**

- Synopsis with read-more/show-less behavior.
- Publisher, publication date, language, ISBN-10/ISBN-13 when available.
- External Preview, More info, and Buy links when supplied by Google Books.
  These leave Shelf and open outside the app.

**Removal caution:** Removing a book deletes related rows through SQLite's
cascade behavior, including its sessions and per-book content. The Shelf-card
removal flow confirms and describes the session impact. The detail overflow's
remove action is a separate path and should be checked before changing removal
behavior or promising that both flows confirm identically.

**Not present:** Reading book text inside Shelf, optical text extraction,
annotations on ebook content, editions/series management, or public reviews.
Quotes are entered by the reader; Shelf does not extract or reproduce book
text.

### 3.6 Reading History

**Purpose:** View and manage completed sessions across the library.

**What is shown**

- All-time session count, pages, and reading time.
- Newest-first session rows with book context.
- The list renders the most recent 200 sessions. If there are more, the UI
  discloses the cap; the summary totals are queried from all history, not just
  those 200 rows.
- Empty states distinguish having no books from having books but no sessions.

**Actions and behavior**

- Add a past session, edit a session, or delete a session.
- The form collects book, date, start/end time, and start/end page. Duration and
  pages read are derived, and validation prevents future dates, negative or
  backward page ranges, and invalid times.
- Deletes require confirmation and explain that history, analytics, streaks,
  and goals change. The delete cannot be undone.
- The currently active session does not appear here; end it from its book's
  session panel.

**Not present:** Search/filter by book or date, pagination beyond the latest
200, session labels/notes, or a built-in history export screen.

### 3.7 Reading Goals

**Supported goal types**

- Books per year.
- Books per month.
- Pages per month.

Each goal has a positive target and a year; monthly goals also have a month.
There is one goal per type and period, so editing that slot replaces rather
than duplicates it.

**Goal card contents:** goal type and period, percent progress, current/target,
remaining amount or “Goal reached,” and edit/delete controls.

**How progress is counted**

- Books goals count books with Finished status in the goal period.
- Page goals count pages from recorded sessions in the goal period.
- Progress is derived from source records, not a separately incremented
  counter.
- Deletion is confirmed and states that reading history is unaffected.
- Empty, loading, and failed-read states are distinct; failed reads can be
  retried.

**Not present:** Goals for reading days, minutes, custom ranges, or multiple
custom metrics.

### 3.8 Settings

**Appearance**

- Light, Dark, or System. The choice is saved locally; System follows the
  device's appearance setting.

**Reading**

- Shortcut to Reading Goals.

**Data**

- Export the library to a versioned JSON backup.
- Import a JSON backup. The app parses and validates it first, previews what it
  contains, then asks before replacing current data. Import is transactional;
  a failed import should leave the existing library intact.
- The transfer format currently writes version 5 and accepts versions 1–5.
  It includes books/metadata, shelf status/progress, profile/settings,
  sessions, goals, notes, bookmarks, quotes, and reviews.
- Exported files are plaintext. Treat them as private data.

**About**

- App version, local-first/product privacy explanation, book count, session
  count, and “Storage: On this device.”

**Not present:** Database encryption controls, scheduled backup, cloud sync,
account controls, or a general set of reading preferences.

## 4. Data and implementation model

### Persisted data

- **Books and shelf entries:** catalogue metadata, status, and current page.
- **Reader profile:** local display name, optional avatar URL, and member-since
  value.
- **Settings:** appearance and retained reading preference fields.
- **Sessions:** book id, start/end timestamps, start/end pages.
- **Goals:** type, target, year, and optional month.
- **Book content:** notes, page bookmarks, manually entered quotes, one private
  review/rating per book.

### Architecture constraints relevant to future features

```text
features/**/presentation → app/state (ShelfState) → domain/repositories
                                                    ↑
                                      data/local (SQLite)
                                      data/google_books (catalogue discovery)
```

- `lib/domain/` is pure Dart; do not add Flutter imports there.
- UI calls application state; features do not import SQLite directly.
- SQLite is the persistence backend. New durable fields usually require a
  schema migration, repository/domain updates, import/export support, and
  migration/transfer tests.
- Keep state operations Future-shaped and report failures as user-readable
  errors. Do not make a failed read look like an empty/zero result.
- Do not add Supabase, Google sign-in, accounts, remote user storage, or sync
  unless the product direction is explicitly changed.
- Google Books is optional catalogue discovery only; preserve an offline path
  for the already-saved library.
- Do not add Riverpod, Bloc, GetIt, Freezed, or a component/UI kit.

## 5. Real opportunities to extend Shelf

These are ideas, not a claim that Shelf is incomplete in every area. Pick one
problem at a time and validate that it is useful before changing the interface
or data model.

### High value / local-first fit

1. **Manual book entry and metadata editing.** Let readers create a local book
   without network access and correct title, author, page count, and genre
   metadata. This directly fills the current dependency on Google Books for
   adding a book. Consider how duplicate detection and missing covers should
   work.
2. **Cross-book notes/quotes library.** Provide a way to find the reader's
   existing notes and saved quotes across all books, with search and links back
   to their source book/page. The content exists today but is managed from
   individual book detail pages.
3. **Library organization.** Reader-defined tags, collections, or series could
   complement the existing status filters. Define the difference between a
   shelf status and a custom collection before implementing this; avoid
   duplicating the current four statuses.
4. **Data-safety improvements.** Consider clearer backup reminders, encrypted
   backup options, or an opt-in device-local app lock. Explain recovery and
   migration behavior before adding encryption: losing a key must not silently
   make the only copy of reading data unusable.

### Useful, but needs a product decision

5. **Session annotations.** Optional session notes/tags could capture context
   such as location or format, but would add schema, editor, import/export,
   analytics, and validation work. Keep fields optional and do not invent
   defaults.
6. **More goal types.** Reading days or reading minutes could support habits
   other than page/book volume. Agree on exact period boundaries and how
   manually entered sessions count before adding goal types.
7. **Local reminders.** Optional notifications could support a reader-chosen
   routine without an account or cloud. Ask for consent and provide clear
   schedule/disable controls; avoid guilt-inducing streak messaging.
8. **Richer local search.** Search/filter by status, genre, reading state,
   progress, and perhaps reader-authored content. Keep online catalogue search
   visibly distinct from local search.
9. **More history controls.** Search by title/date and navigate beyond the
   latest 200 sessions, while keeping all-time totals independent of the
   visible page.
10. **Optional year-in-review.** A shareable summary could be useful, but
    sharing exports personal reading data. Make it reader-triggered, preview
    exactly what leaves the device, and provide a non-sharing/private view too.

### Product-quality work

- Add screenshot/golden coverage for the approved screens and themes if the
  team wants visual regression protection.
- Add CI for formatting, analysis, tests, and an Android build.
- Establish and document a license before publishing or accepting external
  contributions.
- Keep accessibility, large-text, and narrow-screen regression coverage for
  any new interactive surface.

## 6. Handoff prompt for Claude

Copy this context and append the single feature you want Claude to implement:

> You are working on Shelf, an Android-first Flutter reading tracker. It is
> deliberately local-first: SQLite is the backend; there is no account,
> Supabase, Google sign-in, cloud storage, or sync. Google Books is only an
> optional public catalogue search; saved books and reader-created data stay
> local. Read `AGENTS.md`, `docs/design/shelf-ui-baseline.md`,
> `docs/design/android-quality-checklist.md`, this report, and
> `docs/database-schema.md` before changing anything.
>
> The existing UI is reviewed and frozen. Do not change screen structure,
> navigation, spacing, typography, colors, theme, cards, or hierarchy without
> asking first. If the requested feature needs a new visual element and no
> existing pattern can accommodate it, stop and ask before designing it.
>
> Follow the existing architecture: presentation → `ShelfState` → pure-Dart
> domain/repository contracts → local SQLite implementation. Do not import
> SQLite from `lib/features/`. If persistence changes, update the schema
> migration, repositories, transfer/import/export format, and relevant tests;
> do not change schema version or backup semantics casually. Failed reads must
> not be shown as zeros or empty data. Keep actions accessible, destructive
> actions explicit, and new form fields empty unless the user chose a value.
> Avoid adding state-management frameworks or UI kits.
>
> Implement only this requested feature: **[paste one selected feature here]**.
> First identify the affected surfaces and data lifecycle. If scope or behavior
> is ambiguous, ask before choosing. Make focused changes, preserve existing
> behavior, format changed Dart files, and run the narrowest relevant tests,
> `flutter analyze`, and the narrow-layout sweep when UI is touched. Report
> exactly what changed and what was verified.

## 7. Source map

- Root tabs and startup wiring: `lib/main.dart`
- Home: `lib/features/home/presentation/screens/home_screen.dart`
- Shelf and catalogue search: `lib/features/shelf/presentation/screens/shelf_screen.dart`,
  `lib/features/shelf/presentation/widgets/search_sheet.dart`
- Analytics: `lib/features/analytics/presentation/screens/analytics_screen.dart`
- Profile: `lib/features/profile/presentation/screens/profile_screen.dart`,
  `lib/features/profile/presentation/widgets/profile_dashboard.dart`
- Book detail/content: `lib/features/book/presentation/screens/book_detail_screen.dart`,
  `lib/features/book/presentation/widgets/book_content_sections.dart`
- Sessions: `lib/features/session/presentation/screens/reading_history_screen.dart`,
  `lib/features/session/presentation/widgets/session_editor_form.dart`
- Goals: `lib/features/goals/presentation/screens/goals_screen.dart`
- Settings and transfer UI: `lib/features/settings/presentation/screens/settings_screen.dart`
- Local schema: `lib/data/local/local_database.dart`
- Transfer format: `lib/data/transfer/shelf_transfer_service.dart`
- Approved UI baseline: `docs/design/shelf-ui-baseline.md`
- UI quality gate: `docs/design/android-quality-checklist.md`
