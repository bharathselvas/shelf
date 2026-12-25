#!/usr/bin/env bash
# Build shelf-fdroid.apk: the updater-free APK that F-Droid compares with its own
# build. See docs/fdroid/SUBMITTING.md.
#
#   tool/build_fdroid.sh [commit]     (default: HEAD)
#
# This runs F-Droid's own build tool, in F-Droid's own container image, on
# docs/fdroid/app.shelf.reader.yml, so both sides follow the same recipe. Only
# committed files enter the container. The APK is signed afterwards, out here, so
# the signing key never does.
#
# Needs podman, git, python3 and the Android SDK. The first run downloads several
# gigabytes.
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE=registry.gitlab.com/fdroid/fdroidserver:buildserver-trixie
APPID=app.shelf.reader
RECIPE=docs/fdroid/$APPID.yml
SDK="${ANDROID_HOME:-$HOME/Android/Sdk}"
TOOLS="$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)"
OUT="$PWD/build/fdroid"

die() { echo "build_fdroid: $*" >&2; exit 1; }

commit="$(git rev-parse --verify --quiet "${1:-HEAD}^{commit}")" || die "no such commit: ${1:-HEAD}"
version="$(git show "$commit:pubspec.yaml" | sed -n 's/^version:[[:space:]]*//p')"
name="${version%+*}"
code="${version#*+}"
[[ $version == *+* && $code =~ ^[0-9]+$ ]] || die "pubspec version must look like 1.2.3+4"

mkdir -p "$OUT"
rm -f "$OUT/unsigned.apk" "$OUT/shelf-fdroid.apk"
work="$(mktemp -d "$OUT/work.XXXXXX")"
trap 'rm -rf "$work"' EXIT

# A bare copy holding just this commit and its history.
git init -q --bare "$work/src.git"
git -C "$work/src.git" fetch -q \
  --upload-pack 'git -c uploadpack.allowAnySHA1InWant=true upload-pack' \
  "$PWD" "$commit:refs/heads/main"
git -C "$work/src.git" symbolic-ref HEAD refs/heads/main

# The recipe, pointed at this commit. `Binaries:` is dropped because the APK it
# names is the one being made here.
mkdir -p "$work/metadata" "$work/srclibs"
python3 -I - "$RECIPE" "$work/metadata/$APPID.yml" "$name" "$code" "$commit" <<'PY'
import re, sys

source, target, name, code, commit = sys.argv[1:]
text = open(source).read()
for pattern, value in [
    (r"^(  - versionName: ).*$", name),
    (r"^(    versionCode: ).*$", code),
    (r"^(    commit: ).*$", commit),
    (r"^(CurrentVersion: ).*$", name),
    (r"^(CurrentVersionCode: ).*$", code),
    (r"^(Repo: ).*$", "file:///work/src.git"),
]:
    text, count = re.subn(pattern, lambda m: m[1] + value, text, flags=re.M)
    if count != 1:
        sys.exit(f"build_fdroid: expected one match for {pattern}, found {count}")
text = re.sub(r"^(Binaries|AllowedAPKSigningKeys): .*\n", "", text, flags=re.M)
open(target, "w").write(text)
PY
cat > "$work/srclibs/flutter.yml" <<'YML'
RepoType: git
Repo: https://github.com/flutter/flutter.git
YML

# Follows the "fdroid build" job in fdroiddata's .gitlab-ci.yml.
cat > "$work/run.sh" <<'SH'
set -euo pipefail
source /etc/profile.d/bsenv.sh
export GRADLE_USER_HOME=$home_vagrant/.gradle
git clone -q --depth 1 https://gitlab.com/fdroid/fdroidserver.git "$fdroidserver"
git -C "$home_vagrant/gradlew-fdroid" pull -q
git config --system --add safe.directory '*'
cd "$home_vagrant"
cp -R /work/metadata /work/srclibs .
mkdir -p build/srclib logs tmp unsigned .android
chown -R vagrant "$home_vagrant"
fdroid=(sudo --preserve-env --user vagrant env
  "PATH=$fdroidserver:$PATH" "PYTHONPATH=$fdroidserver:$fdroidserver/examples"
  PYTHONUNBUFFERED=true "HOME=$home_vagrant" fdroid)
"${fdroid[@]}" fetchsrclibs "$1" --verbose
"${fdroid[@]}" build --verbose --test --refresh-scanner --on-server --no-tarball "$1"
cp "tmp/${1%:*}_${1#*:}.apk" /work/unsigned.apk
SH

# The build runs as another user inside the container; there is nothing secret here.
chmod -R a+rX "$work"

echo "Building $version from ${commit:0:7}; log: $OUT/build.log"
podman run --rm --memory "${SHELF_BUILD_MEMORY:-10g}" \
  -v "$work:/work:Z" \
  -v shelf-fdroid-srclib:/home/vagrant/build/srclib \
  "$IMAGE" bash /work/run.sh "$APPID:$code" > "$OUT/build.log" 2>&1 ||
  die "the build failed; see $OUT/build.log"
mv "$work/unsigned.apk" "$OUT/unsigned.apk"

# Sign with the release key. Passwords go through the environment, never argv.
eval "$(python3 -I - <<'PY'
import os, shlex

values = {}
if os.path.exists("android/key.properties"):
    for line in open("android/key.properties"):
        key, found, value = line.strip().partition("=")
        if found and not key.startswith("#"):
            values[key.strip()] = value.strip()
for key, env in [
    ("storeFile", "STORE_FILE"),
    ("storePassword", "STORE_PASSWORD"),
    ("keyAlias", "KEY_ALIAS"),
    ("keyPassword", "KEY_PASSWORD"),
]:
    value = values.get(key) or os.environ.get("SHELF_KEYSTORE_" + env, "")
    if key == "storeFile" and value:
        value = os.path.join("android/app", value)  # as Gradle resolves it
    print(f"export SIGN_{env}={shlex.quote(value)}")
PY
)"
[[ -n $SIGN_STORE_FILE && -n $SIGN_STORE_PASSWORD && -n $SIGN_KEY_ALIAS && -n $SIGN_KEY_PASSWORD ]] ||
  die "built $OUT/unsigned.apk, but there are no signing credentials to sign it"
"$TOOLS/apksigner" sign --alignment-preserved true \
  --ks "$SIGN_STORE_FILE" --ks-pass env:SIGN_STORE_PASSWORD \
  --ks-key-alias "$SIGN_KEY_ALIAS" --key-pass env:SIGN_KEY_PASSWORD \
  --out "$OUT/shelf-fdroid.apk" "$OUT/unsigned.apk"
rm -f "$OUT/shelf-fdroid.apk.idsig"
echo "Built $OUT/shelf-fdroid.apk"
