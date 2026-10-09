# Shelf

> Local-first reading tracker for keeping a personal library, tracking reading progress, and reviewing reading history with a durable SQLite-backed shelf.

Shelf is a Flutter app for tracking what you are reading, how far you have progressed, and how your reading habits evolve over time. The default runtime path is intentionally local-first: books are discovered through the Google Books API, but the reader's library and reading data are persisted on-device in SQLite rather than in a remote service. The repository also includes an opt-in Supabase-backed backend and schema files, but the default app flow does not require a cloud account.

## Current status

This project is an active development codebase rather than a fully polished public app release. The local-first feature set is implemented and the repo includes a real SQLite persistence layer, Google Books discovery, reading sessions, analytics, goals and per-book notes/bookmarks/quotes/reviews. At the same time, this checkout still contains analyzer warnings and failing tests, so the repository should be treated as a work in progress rather than a production-ready release.

## Table of contents

- [Project overview](#project-overview)
- [Key features](#key-features)
- [Product workflow](#product-workflow)
- [Architecture](#architecture)
- [System flow](#system-flow)
- [Tech stack](#tech-stack)
- [Repository structure](#repository-structure)
- [Requirements](#requirements)
- [Quick start](#quick-start)
- [Environment variables](#environment-variables)
- [Database and persistence](#database-and-persistence)
- [External integrations](#external-integrations)
- [Authentication and authorization](#authentication-and-authorization)
- [Security](#security)
- [Testing](#testing)
- [Code quality](#code-quality)
- [Build and release](#build-and-release)
- [Deployment](#deployment)
- [Docker and CI/CD](#docker-and-cicd)
- [Limitations](#limitations)
- [Roadmap](#roadmap)
- [Contributing](#contributing)
- [Troubleshooting](#troubleshooting)
- [License](#license)

## Project overview

Shelf is a reading companion app for building and maintaining a digital library. It combines three practical habits:

- discover books through Google Books search
- save them to a personal shelf with reading status and page progress
- review reading activity through sessions, history, goals, and analytics

The product is deliberately local-first. In normal operation, the app stores state in SQLite on the current device and keeps the reader's data available offline. The local persistence model is the primary runtime path; Supabase support exists as an optional cloud backend, not as the default configuration.

The codebase is organized around a clear domain/application/data split. `lib/domain` contains the core models and repository contracts, `lib/data` contains implementation adapters for local SQLite and optional Supabase, and `lib/features` contains the UI flows for home, shelf, analytics, profile, goals, settings and auth.

## Key features

### Core features

- Personal library with add, read, want-to-read, currently reading, and finished states
- Local durable persistence via SQLite with schema migration support
- Google Books-powered search and metadata discovery
- Reading progress tracking by page with commit-on-save behavior
- Reading sessions with start/end times and session history
- Analytics dashboards built from persisted session data
- Reading goals and streak-based summaries
- Per-book notes, bookmarks, quotes, and ratings
- Settings and export/import of shelf data

### Additional features

- Optional Supabase backend via `SHELF_BACKEND=supabase`
- Google sign-in flow for the Supabase runtime path
- Strict local secret handling; app uses public keys only in client config
- Portable JSON export/import for shelf data

## Product workflow

```mermaid
flowchart LR
    User --> Search[Search Google Books]
    Search --> Add[Save book to local shelf]
    Add --> Read[Track progress and reading sessions]
    Read --> Analytics[Aggregate reading history and goals]
    Analytics --> Review[Review streaks, activity and insights]
```

The normal workflow is:

1. Search or browse book metadata.
2. Add a title to the reader's local shelf.
3. Update progress as pages are read.
4. Start and end reading sessions to record time spent.
5. Review day, month and book-level analytics from actual session data.

## Architecture

```mermaid
flowchart TB
    UI[Flutter UI / screens] --> State[ShelfState]
    State --> Local[SQLite repositories]
    State --> Google[Google Books repository]
    State --> Supabase[Supabase repositories, optional]
    Local --> DB[(SQLite database)]
    Google --> Books[Google Books API]
    Supabase --> PG[(Supabase Postgres)]
    Supabase --> Auth[Supabase Auth]
```

### Major components

- `lib/main.dart`: composition root that chooses the active backend and constructs the app state
- `lib/app/state/shelf_state.dart`: the central state holder for the library, reading sessions, goals, settings and derived UI state
- `lib/domain`: domain models and repository contracts; intentionally independent from Flutter and storage concerns
- `lib/data/local`: the default SQLite implementation used on-device
- `lib/data/google_books`: Google Books API integration for discovery and metadata
- `lib/data/supabase`: optional Supabase backend and auth integration
- `lib/features`: UI screens and widgets for the main product flows

## System flow

### Local-first runtime flow

```mermaid
sequenceDiagram
    participant UI as Flutter UI
    participant State as ShelfState
    participant Local as Local repositories
    participant SQLite as SQLite database
    participant Books as Google Books API

    UI->>State: initialize app
    State->>Local: load shelf, settings, profile, sessions
    Local->>SQLite: query persisted user data
    SQLite-->>Local: rows
    Local-->>State: library snapshot
    UI->>Books: search for books
    Books-->>UI: metadata results
    UI->>State: add book to shelf
    State->>Local: persist entry and progress
```

### Supabase opt-in flow

```mermaid
sequenceDiagram
    participant UI as Flutter UI
    participant App as Composition root
    participant Auth as Supabase Auth
    participant Client as Supabase client
    participant DB as Supabase Postgres

    App->>Auth: initialize client
    UI->>Auth: sign in with Google
    Auth-->>Client: session established
    Client->>DB: read/write authenticated rows
```

## Tech stack

| Layer | Technology | Purpose |
| --- | --- | --- |
| App framework | Flutter | Cross-platform app UI and runtime |
| Language | Dart | Application logic and UI |
| Persistence | SQLite via `sqlite3` and `sqlite3_flutter_libs` | Default durable local database |
| Search / metadata | Google Books API | Book discovery and metadata |
| Optional backend | Supabase Flutter SDK | Auth and cloud-backed repositories |
| Storage schema | SQL migrations in `supabase/migrations` | Supabase schema and RLS definitions |
| Testing | `flutter_test` | Unit and widget tests |
| Linting | `flutter_lints` | Static checks |
| Fonts | Bundled Inter font assets | App typography without runtime fetch |

## Repository structure

```text
shelf/
├── android/                  Android project configuration
├── assets/                  bundled app assets and fonts
├── docs/
│   └── database-schema.md   schema notes for the local/Supabase models
├── ios/                     iOS project configuration
├── lib/
│   ├── app/                 app state and UI glue
│   ├── core/                theme, constants and configuration helpers
│   ├── data/                repositories and storage adapters
│   ├── domain/              domain models and contracts
│   ├── features/            screens and widgets by product area
│   └── main.dart            composition root and app bootstrap
├── supabase/
│   └── migrations/          schema and RLS SQL for the cloud path
├── test/                    test suite
├── analysis_options.yaml    Flutter lint configuration
├── dart-define.example.json example runtime config template
├── pubspec.yaml             Flutter package manifest
├── README.md
├── .gitignore
└── feedback.md
```

## Requirements

The repository is configured for Flutter and Android development. The current environment used for verification is:

| Requirement | Verified value | Notes |
| --- | --- | --- |
| Flutter SDK | 3.47.6 stable | Verified via `flutter --version` |
| Dart SDK | 3.13.5 | Included with Flutter |
| Android SDK | 36.0.0 | Required for Android build targets |
| JDK | 17 | Required by the Android toolchain |
| Android Studio / emulator | Optional | Useful for device testing |

Important notes:

- The Flutter SDK must be on `PATH` for `flutter` commands to work.
- `flutter doctor -v` is the authoritative environment check.
- A full JDK is required; JRE installs are not enough for Android builds.

## Quick start

### 1. Clone the repo

```bash
git clone <repository-url>
cd shelf
```

### 2. Install dependencies

```bash
flutter pub get
```

### 3. Run the app locally

```bash
flutter run
```

This is the default local-first configuration. No Supabase environment variables are required to start the app in its default local mode.

### 4. Open the app on a device or emulator

- Android device/emulator: standard Flutter device flow
- Desktop Linux: available in this environment
- Chrome/web: available while the project is configured for web support

### 5. Build Android debug output

```bash
flutter build apk --debug
```

### 6. Run tests

```bash
flutter test
```

## Environment variables

The repo supports a small set of runtime defines for optional integrations. The file `dart-define.example.json` is the tracked template; a real local copy should be created as `dart-define.json` and kept out of version control.

```json
{
  "SHELF_BACKEND": "local",
  "SUPABASE_URL": "https://your-project.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "your-public-publishable-key",
  "GOOGLE_BOOKS_API_KEY": ""
}
```

| Variable | Required | Description |
| --- | --- | --- |
| `SHELF_BACKEND` | No | Controls the runtime backend: `local` (default) or `supabase` |
| `SUPABASE_URL` | Only for `supabase` mode | Public Supabase project URL |
| `SUPABASE_PUBLISHABLE_KEY` | Only for `supabase` mode | Public publishable key; never a service role key |
| `GOOGLE_BOOKS_API_KEY` | No | Optional API key for Google Books requests |

The app intentionally refuses to use a removed `mock` backend and will fail fast if a cloud backend is requested without the required configuration.

## Database and persistence

### Default storage: SQLite

The default runtime backend is SQLite on the local device. The schema is created and migrated in `lib/data/local/local_database.dart` and includes tables for:

- `books`
- `shelf_entries`
- `profiles`
- `settings`
- `reading_sessions`
- `reading_goals`
- `book_notes`
- `bookmarks`
- `book_quotes`
- `book_reviews`

The schema is intentionally additive across versions and preserves user data during migration. The repo also includes a schema document in [docs/database-schema.md](docs/database-schema.md) describing the design in more detail.

### Optional cloud storage: Supabase

The Supabase path is defined in SQL under `supabase/migrations` and includes:

- `profiles`
- `books`
- `user_books`
- row-level security policies for authenticated ownership rules

These migrations are part of the repository and are intended for a linked Supabase project, but they are not automatically applied in the default local mode.

## External integrations

| Integration | Status | Notes |
| --- | --- | --- |
| Google Books API | Implemented | Search and metadata lookup for book discovery |
| Supabase Auth | Implemented in code path | Optional cloud backend; not required for default local mode |
| Supabase Postgres | Schema and RLS defined | Migrations under `supabase/migrations` |
| Local file export/import | Implemented | JSON-based persistence transfer |

There is no deployment platform or hosted backend configured in this repository beyond the optional Supabase artifacts.

## Authentication and authorization

### Default mode

The default app run is local-first and does not require account creation or sign-in.

### Optional Supabase mode

When the app is started with `SHELF_BACKEND=supabase`, the code builds a Supabase client and expects valid configuration values. The architecture is designed to use:

- Supabase Auth for login state
- Supabase project tables for user-owned rows and public catalogue reads
- row-level security policies to limit access to each user's own shelf data

The repository documents this pattern in the migration files and the Supabase repository layer. However, this is explicitly not the default path of the app.

## Security

The repository shows a few concrete security practices:

- public-only Supabase client config is expected; the app is not meant to carry a service-role key
- `dart-define.json` and `.env` files are gitignored
- release signing credentials are kept outside version control
- the app uses `auth.uid()` and RLS-based access in the Supabase models
- raw repository exceptions are not exposed directly to the user in the auth flow

This repository does not claim to provide a complete security review or production hardening beyond the repository's actual patterns and local-first default setup.

## Testing

The repository includes a Flutter test suite under `test/`.

Verified command:

```bash
flutter test
```

Current status from verification:

- the tests run
- the suite currently has failing assertions in `test/library_state_test.dart`
- the failure is in analytics/streak insight behavior, not in startup or config setup

This repo should therefore be treated as a work in progress rather than a test-clean release candidate.

## Code quality

The project uses Flutter linting and static analysis.

Verified command:

```bash
flutter analyze
```

Current status from verification:

- the analyzer runs
- the current tree has existing warnings, including unused imports in `test/library_state_test.dart`

## Build and release

### Android debug build

```bash
flutter build apk --debug
```

### Release signing

Release builds expect signing material to be supplied outside the repo, either through:

- `android/key.properties`
- or environment variables such as `SHELF_KEYSTORE_STORE_FILE`, `SHELF_KEYSTORE_STORE_PASSWORD`, `SHELF_KEYSTORE_KEY_ALIAS`, and `SHELF_KEYSTORE_KEY_PASSWORD`

The code intentionally fails fast if signing details are missing; it does not silently fall back to a debug key.

## Deployment

Deployment configuration is not currently included in this repository. There is no production deployment manifest, no Docker deployment pipeline, and no hosted runtime configuration checked into the project.

## Docker and CI/CD

### Docker

No `Dockerfile` or `docker-compose.yml` is present in the repository.

### CI/CD

There are no GitHub Actions workflows or other pipeline configuration files in this checkout.

## Limitations

This project is intentionally honest about several current limitations:

- The app is local-first by default, not hosted or multi-user.
- The Supabase code path is optional and intentionally cloud-backed, but not the default runtime.
- The repository has active analyzer warnings.
- The Flutter test suite currently fails in the analytics/streak area.
- There is no license file in the repository.
- There is no deployment configuration or production hosting setup in the repository.
- The project is in active development rather than a published production release.

## Roadmap

### Completed

- local SQLite persistence and schema migration
- Google Books search and metadata mapping
- library management with statuses and progress tracking
- reading sessions and session history
- analytics, streaks, insights and goals
- notes, bookmarks, quotes and reviews
- JSON export/import support
- optional Supabase integration artifacts and migration SQL

### In progress

- current verification and cleanup around the analytics/streak tests
- repository hygiene around analyzer warnings
- finalizing the cloud-backed runtime path for authentication and profile integration

### Planned

- completion of any remaining Supabase auth and profile integration work
- formal release hardening and distribution configuration
- production documentation and release process if the project is taken public

## Contributing

1. Fork the repository.
2. Create a feature branch.
3. Install dependencies with `flutter pub get`.
4. Make your changes.
5. Run the relevant tests with `flutter test`.
6. Run linting with `flutter analyze`.
7. Submit a pull request with a clear description of the change.

There are no project-specific branch or commit conventions enforced in the repository itself. The codebase is still evolving and the rules are best treated as normal Flutter project conventions plus clear, reviewable PRs.

## Troubleshooting

### Problem: `flutter` command is not found

Solution:

```bash
export PATH="/path/to/flutter/bin:$PATH"
```

or use your SDK's full install path and reopen your shell.

### Problem: Android toolchain is not configured

Solution:

```bash
flutter doctor -v
flutter config --jdk-dir="/absolute/path/to/jdk-17"
```

### Problem: release builds fail because signing data is missing

Solution:

- create `android/key.properties` or
- provide the required environment variables listed above

### Problem: app is started in Supabase mode without configuration

Solution:

Use the local default path or set the required variables before launching in `supabase` mode.

## License

No explicit license file is present in this repository. As a result, the project does not currently declare a license under which it may be redistributed or reused.

## Acknowledgements

- Flutter and Dart
- Google Books API
- Supabase
- SQLite and the `sqlite3_flutter_libs` stack
- Inter font assets under the SIL Open Font License 1.1, as noted in the bundled font license file at `assets/fonts/OFL.txt`
