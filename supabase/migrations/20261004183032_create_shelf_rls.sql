-- Shelf V1 Row-Level Security.
--
-- Ownership rule throughout: a user reaches exactly their own rows via
-- auth.uid(). The global books catalogue is world-readable (SELECT only);
-- no ordinary client role can write it.

-- ---------------------------------------------------------------------------
-- RLS on everything.
-- ---------------------------------------------------------------------------
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.books ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_books ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------------
-- profiles: own row only. Creation is handled by the on-signup trigger, but
-- INSERT-own is also granted so a missing row is recoverable client-side.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "profiles_select_own" ON public.profiles;
CREATE POLICY "profiles_select_own"
  ON public.profiles FOR SELECT
  TO authenticated
  USING (auth.uid() = id);

DROP POLICY IF EXISTS "profiles_insert_own" ON public.profiles;
CREATE POLICY "profiles_insert_own"
  ON public.profiles FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = id);

DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY "profiles_update_own"
  ON public.profiles FOR UPDATE
  TO authenticated
  USING (auth.uid() = id)
  WITH CHECK (auth.uid() = id);

-- ---------------------------------------------------------------------------
-- user_books: own shelf only, all four operations.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "user_books_select_own" ON public.user_books;
CREATE POLICY "user_books_select_own"
  ON public.user_books FOR SELECT
  TO authenticated
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_books_insert_own" ON public.user_books;
CREATE POLICY "user_books_insert_own"
  ON public.user_books FOR INSERT
  TO authenticated
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_books_update_own" ON public.user_books;
CREATE POLICY "user_books_update_own"
  ON public.user_books FOR UPDATE
  TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "user_books_delete_own" ON public.user_books;
CREATE POLICY "user_books_delete_own"
  ON public.user_books FOR DELETE
  TO authenticated
  USING (auth.uid() = user_id);

-- ---------------------------------------------------------------------------
-- books: public read-only catalogue. Catalogue discovery happens before and
-- without authentication in the V1 flow (search -> view -> add), so anon and
-- authenticated roles may SELECT. No write policies: ordinary clients cannot
-- INSERT / UPDATE / DELETE catalogue rows.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "books_select_public" ON public.books;
CREATE POLICY "books_select_public"
  ON public.books FOR SELECT
  TO anon, authenticated
  USING (true);
