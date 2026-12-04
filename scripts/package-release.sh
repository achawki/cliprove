#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

: "${APP_VERSION:?Set APP_VERSION, for example 1.2.3}"
bash scripts/set-bundle-version.sh --validate
TARGET_ARCH="${TARGET_ARCH:-$(uname -m)}"
case "$TARGET_ARCH" in
  arm64|x86_64) ;;
  *) printf 'Unsupported target: %s\n' "$TARGET_ARCH" >&2; exit 1 ;;
esac
if [[ "$(uname -m)" != "$TARGET_ARCH" ]]; then
  printf 'Run this script on a native %s runner.\n' "$TARGET_ARCH" >&2
  exit 1
fi

bash scripts/build-app.sh
APP="dist/Cliprove.app"
[[ "$(lipo -archs "$APP/Contents/MacOS/Cliprove")" == "$TARGET_ARCH" ]]
ARCHIVE="Cliprove-${APP_VERSION}-macos-${TARGET_ARCH}.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "dist/$ARCHIVE"
# Check the actual distributable, including the executable bit and signature after unzip.
VERIFY_DIR="$(mktemp -d "${TMPDIR:-/tmp}/cliprove-release.XXXXXX")"
trap 'rm -rf "$VERIFY_DIR"' EXIT
ditto -x -k "dist/$ARCHIVE" "$VERIFY_DIR"
test -x "$VERIFY_DIR/Cliprove.app/Contents/MacOS/Cliprove"
codesign --verify --deep --strict "$VERIFY_DIR/Cliprove.app"
cd dist
shasum -a 256 "$ARCHIVE" > "$ARCHIVE.sha256"
printf 'Release asset: %s\n' "$ARCHIVE"
