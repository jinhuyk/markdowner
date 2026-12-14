#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

./build-app.sh

APP_NAME="$(/usr/libexec/PlistBuddy -c 'Print CFBundleDisplayName' Info.plist)"
APP_DIR="$PROJECT_DIR/.build/$APP_NAME.app"
APP_BINARY="$APP_DIR/Contents/MacOS/MDView"
case "$(uname -m)" in
    arm64) OTHER_ARCH=x86_64 ;;
    x86_64) OTHER_ARCH=arm64 ;;
    *) printf 'Unsupported build host\n' >&2; exit 1 ;;
esac
TARGET="$OTHER_ARCH-apple-macosx14.0"
CROSS_BUILD_DIR="$PROJECT_DIR/.build/release-$OTHER_ARCH"
swift build -c release --triple "$TARGET" --scratch-path "$CROSS_BUILD_DIR"
CROSS_BIN_DIR="$(swift build -c release --triple "$TARGET" --scratch-path "$CROSS_BUILD_DIR" --show-bin-path)"

STAGING="$(mktemp -d "$PROJECT_DIR/.build/dmg.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
mkdir -p "$STAGING/image"

xcrun lipo -create "$APP_BINARY" "$CROSS_BIN_DIR/MDView" -output "$STAGING/MDView"
install -m 755 "$STAGING/MDView" "$APP_BINARY"
codesign --force --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

ditto "$APP_DIR" "$STAGING/image/$APP_NAME.app"
ln -s /Applications "$STAGING/image/Applications"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)"
OUTPUT_DIR="$PROJECT_DIR/.build/dist"
DMG_NAME="$APP_NAME-$VERSION-universal.dmg"
mkdir -p "$OUTPUT_DIR"
hdiutil create -ov -volname "$APP_NAME" -srcfolder "$STAGING/image" -fs HFS+ -format UDZO "$OUTPUT_DIR/$DMG_NAME"
hdiutil verify "$OUTPUT_DIR/$DMG_NAME"
(cd "$OUTPUT_DIR" && shasum -a 256 "$DMG_NAME" > "$DMG_NAME.sha256")

printf '\nBuilt %s\n' "$OUTPUT_DIR/$DMG_NAME"
