#!/usr/bin/env bash
# Publish the built release APK so installed copies of Shelf can update to it.
#
#   1. Raise `version:` in pubspec.yaml (the number after + must go up).
#   2. Commit and push, so the release tag points at what was built.
#   3. flutter build apk --release
#   4. tool/build_fdroid.sh
#   5. tool/release.sh "What changed"
#
# The repo is public, so this refuses to publish anything that would leak a key
# or that installed copies could not upgrade to. Android only installs an update
# signed with the same key as the copy already on the phone.
set -euo pipefail
cd "$(dirname "$0")/.."

REPO="${SHELF_RELEASES_REPO:-bharathselvas/shelf}"
APK=build/app/outputs/flutter-apk/app-release.apk
# The updater-free build that F-Droid compares with its own.
FDROID_APK=build/fdroid/shelf-fdroid.apk
SDK="${ANDROID_HOME:-$HOME/Android/Sdk}"
TOOLS="$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)"
NOTES="${1:-}"
# The certificate every release must be signed with. Fixed here so that even
# the first release cannot go out under the wrong key.
EXPECTED_CERT="${SHELF_EXPECTED_CERT:-dc6429c2079047fcf80934cd715b5491f9aa06b08de3c1f2e728347ecdaabafc}"

die() { echo "release: $*" >&2; exit 1; }

[[ -f $APK ]] || die "no release APK; run: flutter build apk --release"
[[ -f $FDROID_APK ]] || die "no F-Droid APK; run: tool/build_fdroid.sh"

version="$(sed -n 's/^version:[[:space:]]*//p' pubspec.yaml)"
name="${version%+*}"
code="${version#*+}"
[[ $version == *+* && $code =~ ^[0-9]+$ ]] || die "pubspec version must look like 1.2.3+4"

google_key=""
if [[ -f dart-define.json ]]; then
  google_key="$(python3 -I -c 'import json; print(json.load(open("dart-define.json")).get("GOOGLE_BOOKS_API_KEY", ""))')"
fi

check_apk() {
  local apk="$1" badging cert
  badging="$("$TOOLS/aapt2" dump badging "$apk")"
  [[ $badging == *"name='app.shelf.reader' versionCode='$code' versionName='$name'"* ]] ||
    die "$apk is not $version; rebuild it"

  cert="$("$TOOLS/apksigner" verify --print-certs "$apk" 2>/dev/null |
    sed -n 's/^.*certificate SHA-256 digest: //p' | head -1)"
  [[ $cert == "$EXPECTED_CERT" ]] ||
    die "$apk is signed with '${cert:-nothing}', not the key installed copies expect"

  # A key built into a public APK can be read by anyone who downloads it.
  # Not grep -q: it stops at the first match, which breaks the pipe, and with
  # pipefail that reads as "not found".
  if [[ ${#google_key} -ge 20 ]] &&
    unzip -p "$apk" 'lib/*/libapp.so' | grep -caF -- "$google_key" >/dev/null; then
    die "$apk contains your Google Books key; rebuild without --dart-define-from-file"
  fi
}
check_apk "$APK"
check_apk "$FDROID_APK"
# The two are easy to mix up: only the F-Droid one must be unable to install updates.
fdroid_permissions="$("$TOOLS/aapt2" dump permissions "$FDROID_APK")"
[[ $fdroid_permissions != *REQUEST_INSTALL_PACKAGES* ]] ||
  die "$FDROID_APK still has the in-app updater; run: tool/build_fdroid.sh"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

tag="v$name"
tags="$(gh release list -R "$REPO" --limit 100 --json tagName --jq '.[].tagName')" ||
  die "cannot read $REPO"
! grep -qxF -- "$tag" <<<"$tags" || die "$tag is already published; raise the version"
if [[ -n $tags ]]; then
  gh release download -R "$REPO" -p latest.json -D "$work"
  last="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["versionCode"])' "$work/latest.json")"
  ((code > last)) || die "build number $code must be higher than the published $last"
fi

cp "$APK" "$work/shelf.apk"
cp "$FDROID_APK" "$work/shelf-fdroid.apk"
python3 -I - "$work" "$name" "$code" "$REPO" "$tag" "$NOTES" <<'PY'
import hashlib, json, sys
from urllib.parse import quote

work, name, code, repo, tag, notes = sys.argv[1:]
with open(f"{work}/shelf.apk", "rb") as apk:
    digest = hashlib.file_digest(apk, "sha256").hexdigest()
with open(f"{work}/latest.json", "w") as out:
    json.dump(
        {
            "versionName": name,
            "versionCode": int(code),
            "apkUrl": f"https://github.com/{repo}/releases/download/{quote(tag)}/shelf.apk",
            "sha256": digest,
            "notes": notes,
        },
        out,
    )
PY

gh release create "$tag" -R "$REPO" --title "Shelf $name" \
  --latest --notes "${NOTES:-Shelf $name}" "$work/shelf.apk" \
  "$work/shelf-fdroid.apk" "$work/latest.json"
echo "Published $version. Phones offer it on their next daily check."
