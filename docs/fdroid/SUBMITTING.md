# Submitting Shelf to F-Droid

F-Droid is an app store for free software. It builds each app from its public
source, following a recipe file kept in F-Droid's **fdroiddata** repository on
GitLab. Ours is [`app.shelf.reader.yml`](app.shelf.reader.yml).

## Where things stand

- The first request, [!63459](https://gitlab.com/fdroid/fdroiddata/-/merge_requests/63459),
  was opened on 21 December 2026 and closed the same day: "come back when ready".
- F-Droid asks for **6 months of active public development**. This repository
  went public on 3 October 2026, so do not reapply before **3 April 2027**.
- The pipelines on that request failed without running any jobs, so F-Droid's
  servers have not built the recipe yet. `tool/build_fdroid.sh` runs the same
  build here.

## Signing: a reproducible build

F-Droid builds Shelf itself, then compares the result with the
`shelf-fdroid.apk` on our release page. If they match, it publishes **our** APK,
signed with our key. That lets people move between the GitHub and F-Droid
versions without losing their library.

- `shelf.apk` has the in-app updater, which F-Droid does not allow.
  `shelf-fdroid.apk` is the same app built with `SHELF_UPDATES=false`.
- Every release needs both files. `tool/release.sh` refuses to publish without
  them. If `shelf-fdroid.apk` does not match, F-Droid skips that version.
- The keystore never goes to F-Droid, GitHub or GitLab. **Back it up**, with its
  passwords, in two safe places.
- This cannot be added later: once F-Droid publishes an app under its own key,
  that key stays.

## Each release

1. Raise `version:` in `pubspec.yaml`, add
   `fastlane/metadata/android/en-US/changelogs/<versionCode>.txt`, commit and push.
2. `flutter build apk --release`
3. `tool/build_fdroid.sh`
4. `tool/release.sh "What changed"`

To change the Flutter version, edit `.github/workflows/quality.yml`. The recipe
reads it from there.

## Applying again (from 3 April 2027)

1. In `app.shelf.reader.yml`, set `versionName`, `versionCode`, `commit` (the full
   hash the release tag points to), `CurrentVersion` and `CurrentVersionCode` to
   the latest release.
2. Copy it to `metadata/app.shelf.reader.yml` on the `app.shelf.reader` branch of
   the GitLab fork, without the comment lines at the top. Update the branch from
   F-Droid's `master` first.
3. Reopen !63459, or open a new request that links to it, titled `New app: Shelf`.
   Fill in the template and say what changed since the first request.
4. If GitLab asks for a phone number or a card before running the checks, **do not
   give one**. F-Droid's template says to leave a comment, and they will start them.
5. Answer reviewers' questions promptly and truthfully, including about how the
   app was written.

After it is merged, F-Droid checks our tags every day and picks up new versions.

## What reviewers may ask

- **One APK instead of one per CPU type.** Flutter gives split APKs much higher
  version codes (2005 instead of 5). Android will not install a lower code over a
  higher one, so nobody could go back to the GitHub version. We can split if they
  insist.
- **SQLite.** `sqlite3_flutter_libs` takes its compiled library from Maven Central,
  which F-Droid's policy allows. Nothing compiled is kept in this repository.
- **`NonFreeNet`.** Search uses Open Library, which is free software. The flag is
  for the optional Google Books search, which needs the reader's own key.
