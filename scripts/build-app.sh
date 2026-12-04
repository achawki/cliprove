#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

export CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/cliprove-clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
swift build -c release --disable-sandbox --build-system native
BIN_DIR="$(swift build -c release --disable-sandbox --build-system native --show-bin-path)"
APP="$(pwd)/dist/Cliprove.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" .build/AppIcon.iconset
cp "$BIN_DIR/Cliprove" "$APP/Contents/MacOS/Cliprove"
cp Resources/Info.plist "$APP/Contents/Info.plist"
bash scripts/set-bundle-version.sh "$APP/Contents/Info.plist"
swift -module-cache-path "$CLANG_MODULE_CACHE_PATH" scripts/make-icon.swift .build/AppIcon.iconset
iconutil -c icns .build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
cp .build/AppIcon.iconset/icon_512x512@2x.png Resources/AppIcon.png
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
plutil -lint "$APP/Contents/Info.plist"
printf '\nBuilt %s\nDrag it to Applications, then open it.\n' "$APP"
