# Security policy

## Supported versions

Only the [latest release](https://github.com/bharathselvas/shelf/releases/latest)
gets security fixes. Shelf updates itself, so please update first.

## Reporting a vulnerability

Please **do not open a public issue** for a security problem.

Use GitHub's private reporting instead:
[Report a vulnerability](https://github.com/bharathselvas/shelf/security/advisories/new).

Say what you found, how to reproduce it, and which version you tested. You
should get a first reply within a week. Once a fix is released, you will be
credited in the release notes unless you prefer not to be.

## What is in scope

- Reading or changing a reader's library from another app or from a crafted
  backup or import file.
- The in-app updater: how it finds, downloads, verifies and installs an update.
- Anything that leaks a Google Books API key or other secrets.
- Release signing: the repo must never contain a keystore or key.

## What to know

- All reader data stays in a SQLite database on the phone. There are no
  accounts and no servers run by this project.
- Exported backups are plain-text JSON by design. Handling them safely is the
  reader's job, but a way to make that easier is a fine suggestion.
- Network use is limited to book search (Open Library or Google Books), cover
  images, and the GitHub release check. See the privacy section of the [README](README.md#your-privacy).
