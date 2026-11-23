# Local SQLite schema

SQLite is Shelf's only persistence backend. The schema is defined and migrated
in [`lib/data/local/local_database.dart`](../lib/data/local/local_database.dart);
this document describes its current version, not a separate schema contract.

## Database version

Current version: **6** (`shelfSchemaVersion`).

Migrations are additive and preserve existing reader data:

- v1: books, shelf entries, profile, and settings
- v2: additional book metadata
- v3: reading sessions
- v4: reading goals and per-book notes, bookmarks, quotes, and reviews
- v5: quote favorites and standalone personal quotes
- v6: book acquisition source, price, currency, and date

SQLite foreign-key enforcement is enabled on each connection. Tables with
book-owned records cascade-delete those records when a book is removed.

## Tables

| Table | Purpose |
| --- | --- |
| `books` | Saved book metadata, including provider links, publication details, and acquisition details |
| `shelf_entries` | Shelf status and current page for each saved book |
| `profiles` | Local reader display name and profile details |
| `settings` | Local appearance and reading preferences |
| `reading_sessions` | Start/end timestamps and page range for a reading session |
| `reading_goals` | Yearly and monthly reading targets |
| `book_notes` | Reader-authored notes, optionally associated with a page |
| `bookmarks` | One bookmark per book and page |
| `book_quotes` | Reader-entered quotes, optionally associated with a page |
| `personal_quotes` | Reader-written quotes without a book attribution |
| `book_reviews` | A private local rating and review for a book |

Database constraints enforce important invariants, including valid page ranges,
positive goal targets, bookmark uniqueness, and review ratings from 1 to 5.
Domain models also validate and normalize these values before persistence.

## Data ownership and transfer

All rows belong to the local app installation; there are no user accounts,
remote tables, or sync operations. Google Books is used only to discover book
metadata. Once a reader adds a book, its metadata and all reader-created data
are stored locally.

The versioned JSON transfer format currently writes v5 and accepts v1–v5. It
includes acquisition details, personal quotes, and favorite state. It is
implemented in
[`lib/data/transfer/shelf_transfer_service.dart`](../lib/data/transfer/shelf_transfer_service.dart).
Imports are parsed and validated before replacing stored data in a transaction.
Export files are plaintext and should be handled as private data.
