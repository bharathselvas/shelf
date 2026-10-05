# Shelf — session handoff (feedback.md)

Written 2026-10-04 (UTC). Read this first in a fresh session instead of
re-auditing the repo from scratch.

## 1. What this project is

Flutter reading-tracker ("Shelf — Your personal reading companion") at
`/home/bharath/projects/shelf`. UI-first build reconstructed from a Figma
design; all data currently mock/in-memory. No backend, no auth.

## 2. Phase status

| Phase | State |
| ----- | ----- |
| 0 Baseline, 1A build config, 1B prototype + Figma UI | done |
| 2A Domain + repository seam | done |
| 2B App-state stabilization | done |
| 3.1 Supabase infra/config foundation | done, uncommitted |
| 3.2 Schema + RLS migrations | done, uncommitted |
| 3.3 Supabase repository implementations | done, uncommitted, 165 tests |
| 3.4 Authentication | NOT STARTED — the blocking dependency |

Phase 3.3 shipped `lib/data/supabase/` (3 repositories, 3 mappers, an error
taxonomy, an auth-context helper and a PostgREST error translator) and wired
backend selection into `main()`. **Uncommitted.**

## 3. Git state — READ BEFORE TOUCHING ANYTHING

- `HEAD = 797533d` (Phases 1B–2B committed).
- **Uncommitted work on top** (Phases 3.1 + 3.2 + 3.3, deliberately
  uncommitted):
  - Modified: `.gitignore`, `README.md`, `feedback.md`, `lib/main.dart`,
    `pubspec.yaml`, `pubspec.lock`
  - New: `dart-define.example.json`, `lib/core/config/`,
    `lib/data/supabase/**`, `supabase/migrations/*`, `docs/database-schema.md`,
    `test/supabase_config_test.dart`, `test/supabase_mappers_test.dart`,
    `test/supabase_error_translator_test.dart`,
    `test/supabase_unauthenticated_test.dart`,
    `test/supabase_architecture_test.dart`
- Run `git status --short` first; do NOT reset/discard. No commit was made
  for 3.1/3.2/3.3 (per those phases' instructions — user commits manually).
- Phase 3.3 added **no** dependencies. The only dep delta vs HEAD is
  `supabase_flutter` from Phase 3.1.

## 4. Architecture (do not redesign)

```text
features/ → app/state (ShelfState, ChangeNotifier) → domain contracts
                                                        ↑ (implements)
main.dart → data/mock/* (current) / future data/supabase/*
```

- `lib/domain/` is pure Dart — zero Flutter imports (enforced by grep).
- `ShelfBook` owns invariants (clamp `0..totalPages`, finish snaps to 100%,
  zero-page safe). `Book` immutable. Status: WANT_TO_READ/READING/FINISHED.
- Repos are `Future`-shaped. `ShelfState` enforces transition legality;
  unexpected repo errors → `false` + `lastError` (never throws into UI).
- `ShelfApp.state` is required (no hidden mock fallback; tests use
  `test/test_state.dart::testMocks`).
- No Riverpod/Bloc/GetIt/Freezed. No backend packages except
  `supabase_flutter ^2.18.0`.
- Supabase refs live ONLY in `lib/core/config/*`, `lib/main.dart`, config test.

## 5. Supabase specifics (3.1 + 3.2)

- Config: `--dart-define` / `--dart-define-from-file=dart-define.json`
  (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`; legacy `SUPABASE_ANON_KEY`
  fallback). Template `dart-define.example.json` is safe to commit;
  real `dart-define.json`/`.env*` are gitignored (verified both ways).
- 2.18.0 renamed `anonKey` → `publishableKey` — already migrated.
- Single init: `SupabaseBackend.initialize()` from `main()` only; unconfigured
  app runs mocks with a notice (verified live on emulator).
- Migrations (NOT applied anywhere — no project exists):
  `supabase/migrations/20261004183031_create_shelf_schema.sql` then
  `...183032_create_shelf_rls.sql`. Tables: `profiles` (id = auth.users.id),
  `books` (text PK, public read-only), `user_books` (composite PK, status
  enum, page checks). RLS: own-row-only; books SELECT for anon+authenticated.
- Auto-profile trigger `on_auth_user_created` included (SECURITY DEFINER,
  locked search_path).
- **Next up is Phase 3.4** (authentication). Until then a *configured* app
  cannot start: `user_books`/`profiles` are RLS-protected and need a session,
  so the repositories throw `SupabaseRepositoryException.unauthenticated` and
  `main()` shows `ShelfStartupFailureApp`. Verified live on the emulator.
  Never invent credentials; never weaken RLS to make tests pass.

## 5a. Open issues found in Phase 3.3 (each needs a decision)

1. **No `books` seed data.** Schema exists but the catalogue is empty, so a
   real backend shows an empty search sheet. Needs a seed migration or an
   admin load — deliberately not added (out of phase scope).
2. **Genre search is whole-element only.** Postgres cannot `ILIKE` a `text[]`,
   so `genres` uses array containment (`cs`). Title/author substring search is
   full contract parity; searching `fic` will not find the `Fiction` genre.
   Full parity needs a new index or SQL function — i.e. a migration, so it
   was reported rather than silently added.
3. **`profiles.member_since` is never written** (the Phase 3.2 signup trigger
   does not set it), so Profile renders "Reading since" with no value. Needs
   either a trigger/schema change or a conditional label — both out of scope.
4. **No remote verification was possible.** No Supabase project exists, the
   migrations have never been applied, and the repositories are verified only
   offline (mapping, error classification, unauthenticated behaviour, mock-mode
   regression). Treat them as unproven against a live database until then.
5. `readingGoal` and `appearance` still live only on `ShelfState` with no
   persistence seam — unrelated to 3.3, still true.

## 6. Environment gotchas (learned the hard way)

- Flutter is at `~/flutter/bin` — NOT on default PATH. Prefix every Flutter
  command: `export PATH="$HOME/flutter/bin:$PATH"`.
- `adb` is at `~/Android/Sdk/platform-tools/adb` (not on PATH either).
- Emulator `emulator-5554` (Pixel 10 Pro XL, 1344×2992) usually already
  running. `flutter install` once deployed a STALE release APK — always
  `flutter build apk --debug` + `adb install -r <debug-apk>` + verify via
  screenshot. Release/debug signature clash requires `adb uninstall` first.
- `input tap` needs device pixels (screenshots come back ~904px wide;
  use `uiautomator dump` for exact bounds — Flutter text is invisible to it,
  but content-desc buttons appear).
- Mock catalogue cover URLs are wrong upstream (e.g. "Interior Architecture"
  loads a Fantastic Mr. Fox cover) — known mock-data issue, not a bug.
- App id is `app.shelf.reader`, **not** `com.example.shelf`. Launch with
  `adb shell am start -n app.shelf.reader/.MainActivity`.
- The emulator is often NOT running; start it with
  `~/Android/Sdk/emulator/emulator -avd Pixel_10_Pro_XL -no-snapshot-load`
  and wait for `sys.boot_completed`.
- `dart format` is NOT this project's convention — 20 of 35 pre-existing
  files would be reformatted. Do not run it; `flutter analyze` is the gate.
- Baseline health: `flutter analyze` clean, `flutter test` 165/165 green
  (103 pre-existing + 62 added in Phase 3.3).

## 7. Open items / watch-outs

- README "Known issues" now lists the prototype-era gaps plus the four
  Phase 3.3 backend caveats.
- Phase 3.4 must NOT weaken RLS, fabricate a session, or reintroduce a
  hardcoded user id to get the app past `ShelfStartupFailureApp`.
- User prefers: verify on emulator with screenshots; concise reports, no
  emojis; commit only when explicitly asked.
