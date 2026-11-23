# Shelf release checklist

## Engineering gates

- [x] Preserve current worktree changes; no commit or push made.
- [x] `flutter pub get`; verify `share_plus` 12.0.2 and `file_picker` 10.3.10.
- [x] `flutter test --reporter compact` — 658 passed, 1 network test skipped.
- [x] `flutter analyze` — clean.
- [x] `flutter build apk --debug` — passed.
- [x] Android SDK package licenses — all accepted.
- [x] Disable Android Auto Backup and exclude local databases/files/preferences from cloud and device-transfer backup rules.
- [x] Install/launch QA debug package on Pixel 10 Pro XL emulator.
- [x] Inspect main tabs in Light and Dark; exercise Light/Dark/System settings and restart behavior.
- [x] Populate isolated QA library and verify catalogue add, details, page progress, restart persistence, a session, bookmark, quote, share styles, and offline local-data access on emulator.
- [x] Verify live Google Books search using ignored local `dart-define.json` configuration.
- [ ] Complete history editing, goals, review, and import/export UI regression on device.
- [ ] Physical OPPO end-to-end QA; launch, Home, and Book Details only were inspected.
- [ ] Complete TalkBack semantics and touch-target review; at 200% font scaling Home remained readable but Shelf's horizontal row clipped.
- [ ] Resolve Shelf horizontal row clipping at 200% Android text scale after UI review/approval, per the frozen-UI rule.
- [ ] Resolve or accept future Flutter/KGP plugin migration warning before upgrading toolchain.

## Release identity and artifact

- [x] Keep production application ID `app.shelf.reader` unchanged.
- [x] Confirm release build fails closed when signing details are missing.
- [ ] Owner supplies existing keystore and credentials via ignored `android/key.properties` or secure CI variables.
- [ ] Verify production signing certificate matches the established distribution identity.
- [ ] Build `flutter build appbundle --release` and, if required, `flutter build apk --release`.
- [ ] Inspect artifact metadata/signature, install and smoke-test release artifact, record SHA-256 and file size.
- [ ] Do not publish until owner explicitly approves.

## Store and privacy materials

- [ ] Owner approves app name and store description drafts in `production-readiness.md`.
- [ ] Prepare store screenshots with representative, owner-approved data.
- [ ] Confirm final launcher/store icon.
- [ ] Owner provides/reviews privacy policy and completes applicable Play data-safety and content-rating declarations.
- [ ] Confirm Google Books API key restrictions and final catalogue behavior.
- [ ] Review plaintext backup handling and user-facing privacy wording.

