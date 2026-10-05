# Shelf V1 database schema

Minimal PostgreSQL contract for Shelf V1, derived field-by-field from
`lib/domain/models/*`. Only what the current product uses.

```text
auth.users (Supabase-managed)
  │ 1:1, ON DELETE CASCADE
  ▼
profiles (id = auth.users.id)
  │ 1:N, ON DELETE CASCADE
  ▼
user_books (PK user_id + book_id) ──N:1──► books (global catalogue)
```

## Tables

**profiles** — the reader. `id uuid PK → auth.users(id)`; `display_name`
(non-null, default `'Reader'`), `avatar_url?`, `member_since?` (plain text,
mirroring the all-string domain model — no fake date semantics);
`created_at`/`updated_at` DB-managed.

**books** — global catalogue, not user-owned. `id text PK` (domain IDs are
strings; the domain carries no provider IDs, so no provider columns);
`title`, `author`, `cover_url` (non-null, empty-string defaults);
`synopsis?`; `genres text[]` (default `{}`); `page_count int ≥ 0`
(domain permits unknown page counts as `0`); `created_at`. No `updated_at`
(nothing may update catalogue rows).

**user_books** — one reader × one book. `user_id → profiles`,
`book_id → books`, both `ON DELETE CASCADE`; `status reading_status`
(`WANT_TO_READ`/`READING`/`FINISHED`, default `WANT_TO_READ`);
`current_page ≥ 0`; `page_count ≥ 0` (per-row snapshot of the progress
denominator the domain requires); `CHECK (current_page <= page_count)`;
`PRIMARY KEY (user_id, book_id)` (duplicate adds impossible);
`created_at`/`updated_at` DB-managed.

## Ownership & RLS

- RLS enabled on all three tables.
- `profiles`: authenticated users SELECT/INSERT/UPDATE own row only
  (`auth.uid() = id`). Rows are created by the `on_auth_user_created`
  trigger (`SECURITY DEFINER`, fixed `search_path`, copies no auth secrets).
- `user_books`: authenticated users SELECT/INSERT/UPDATE/DELETE own rows
  only (`auth.uid() = user_id`).
- `books`: world-readable catalogue (`anon, authenticated` SELECT); **no**
  client write policies.

## Indexes

- `(user_id, status)` on `user_books` (shelf tabs; the PK already covers
  single-user lookups).
- Trigram GIN on `books(title)` (case-insensitive catalogue search;
  `pg_trgm` in `extensions` schema).

## Applying migrations

No Supabase project exists yet, so these have not been applied anywhere.
When one does (Supabase Dashboard → SQL editor, or `supabase db push`
against a linked project, in filename order):

1. `supabase/migrations/20261004183031_create_shelf_schema.sql`
2. `supabase/migrations/20261004183032_create_shelf_rls.sql`

Then verify in **Table Editor / Authentication → Policies** that the three
tables, the `reading_status` enum, and the eight policies exist.

## Intentionally NOT in V1

Sessions, streaks, goals, analytics, notes, reviews, social, provider IDs,
acquisition dates, book `updated_at`, admin catalogue management.
