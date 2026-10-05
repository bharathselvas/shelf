-- Shelf V1 schema: profiles, books, user_books.
--
-- Derived field-by-field from the current domain contract
-- (lib/domain/models/*): only what V1 actually uses. No sessions, goals,
-- analytics, notes, reviews or social data.
--
-- Conventions: database-managed timestamptz everywhere mutable records live;
-- soft text fields mirror the all-string domain models (no fake date types).

-- ---------------------------------------------------------------------------
-- Reading status: exactly the three domain states, nothing more.
-- ---------------------------------------------------------------------------
DO $$ BEGIN
  CREATE TYPE public.reading_status AS ENUM (
    'WANT_TO_READ',
    'READING',
    'FINISHED'
  );
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

-- ---------------------------------------------------------------------------
-- profiles: 1:1 with auth.users. id IS the auth user id (UUID).
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  display_name text NOT NULL DEFAULT 'Reader',
  avatar_url text,
  member_since text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- books: global catalogue, NOT user-owned. No user_id / status / progress
-- columns here — those live in user_books. No provider-id columns: the
-- current domain model carries no external provider identifiers.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.books (
  id text PRIMARY KEY,
  title text NOT NULL,
  author text NOT NULL DEFAULT '',
  cover_url text NOT NULL DEFAULT '',
  synopsis text,
  genres text[] NOT NULL DEFAULT '{}',
  page_count integer NOT NULL DEFAULT 0 CHECK (page_count >= 0),
  created_at timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------
-- user_books: one reader's relationship with one book.
-- page_count is a per-row snapshot of the progress denominator the domain
-- requires (progress = current_page / page_count); finished rows carry
-- current_page = page_count via the application layer.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_books (
  user_id uuid NOT NULL REFERENCES public.profiles (id) ON DELETE CASCADE,
  book_id text NOT NULL REFERENCES public.books (id) ON DELETE CASCADE,
  status public.reading_status NOT NULL DEFAULT 'WANT_TO_READ',
  current_page integer NOT NULL DEFAULT 0 CHECK (current_page >= 0),
  page_count integer NOT NULL DEFAULT 0 CHECK (page_count >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, book_id),
  CHECK (current_page <= page_count)
);

-- ---------------------------------------------------------------------------
-- Indexes for the V1 access patterns only.
-- ---------------------------------------------------------------------------
-- Trigram support for the catalogue title search below.
CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA extensions;

-- The (user_id, book_id) primary key already covers single-user lookups;
-- this adds status filtering for the shelf tabs.
CREATE INDEX IF NOT EXISTS user_books_user_id_status_idx
  ON public.user_books (user_id, status);
-- Case-insensitive title search for the catalogue search flow.
CREATE INDEX IF NOT EXISTS books_title_trgm_idx
  ON public.books USING gin (title gin_trgm_ops);

-- ---------------------------------------------------------------------------
-- updated_at maintenance: tiny auditable trigger, mutable tables only.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS set_profiles_updated_at ON public.profiles;
CREATE TRIGGER set_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

DROP TRIGGER IF EXISTS set_user_books_updated_at ON public.user_books;
CREATE TRIGGER set_user_books_updated_at
  BEFORE UPDATE ON public.user_books
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- ---------------------------------------------------------------------------
-- Automatic profile creation on signup: auth.users INSERT -> profiles INSERT.
-- SECURITY DEFINER is required (new users cannot write profiles yet) and is
-- locked down: fixed search_path, inserts own id only, no auth data copied
-- beyond an optional display name + avatar.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, display_name, avatar_url)
  VALUES (
    NEW.id,
    COALESCE(
      NULLIF(NEW.raw_user_meta_data ->> 'display_name', ''),
      split_part(NEW.email, '@', 1),
      'Reader'
    ),
    NULLIF(NEW.raw_user_meta_data ->> 'avatar_url', '')
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
