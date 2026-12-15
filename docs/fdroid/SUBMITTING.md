# Submitting Shelf to F-Droid

F-Droid is an app store for free software. It does not take our APK: it builds
the app from this repository's source and signs it with its own key. To ask for
that, we add one recipe file to F-Droid's repository, **fdroiddata**, which
lives on GitLab.

Everything on our side is ready:

- the tag `v1.2.2` (version code 4) is published,
- `flutter build apk --release --dart-define=SHELF_UPDATES=false` builds the
  updater-free version without any signing key,
- the store text and screenshots are in `fastlane/metadata/android/en-US/`,
- the recipe is [`app.shelf.reader.yml`](app.shelf.reader.yml).

## Steps

1. **Make a GitLab account** at <https://gitlab.com> and turn on two-factor
   authentication.
2. **Fork fdroiddata.** Open <https://gitlab.com/fdroid/fdroiddata> and click
   **Fork**, then **Fork project** (the defaults are fine).
3. **Add the recipe in your fork.**
   - Make a new branch called `app.shelf.reader`.
   - In the `metadata/` folder, create `app.shelf.reader.yml`.
   - Paste the contents of [`app.shelf.reader.yml`](app.shelf.reader.yml) from
     this folder. You can leave out the comment lines at the top.
   - Commit it with the message `New app: Shelf`.
4. **Open a merge request** from your branch to `fdroid/fdroiddata` (target
   branch `master`). Use the "App inclusion" template if GitLab offers it, and
   tick what is true for Shelf: the license is GPL-3.0, there are no trackers
   or ads, the source is public, and it needs no account. Mention that book
   search uses the Google Books API with the reader's own key (that is the
   `NonFreeNet` flag in the recipe).
5. **Wait for the checks.** A pipeline runs on your merge request and builds the
   app. Volunteers also read it and may ask for changes. If anything fails or a
   reviewer asks something, copy the message into a conversation with Claude
   Code and we will fix it.
6. **After it is merged**, the app appears in F-Droid within a few days. Later
   releases are picked up automatically from new tags (`AutoUpdateMode`), so for
   each release just push a tag like `v1.2.3` with a higher `versionCode` in
   `pubspec.yaml`.

## Things reviewers may ask about

- **Flutter version.** The recipe asks for `flutter@3.47.6`. If F-Droid does not
  have that exact version yet, they will say so, and the recipe should name a
  version they do have (and `pubspec.yaml` and the CI workflow may need to match).
- **Native libraries.** `sqlite3_flutter_libs` ships SQLite as a compiled
  library. F-Droid's scanner may want it built from source.
- **APK size.** The build is one universal APK (about 65 MB). F-Droid can split
  it by CPU type if they prefer.

None of these have been tested against F-Droid's own build server yet.

## Two things to remember

- **Different signing keys.** F-Droid signs with its own key, so a copy installed
  from GitHub cannot be updated to the F-Droid version, or back. Switching needs
  an export, an uninstall, an install and an import. The README's FAQ says so.
- **Never put the keystore anywhere in this process.** F-Droid never needs it.
