#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
EXECUTABLE="$BIN_DIR/MDView"
APP_NAME="$(/usr/libexec/PlistBuddy -c 'Print CFBundleDisplayName' Info.plist)"
APP_DIR="$SCRIPT_DIR/.build/$APP_NAME.app"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources" "$APP_DIR/Contents/Frameworks"

cp "$EXECUTABLE" "$APP_DIR/Contents/MacOS/MDView"
chmod +x "$APP_DIR/Contents/MacOS/MDView"
cp "$SCRIPT_DIR/Info.plist" "$APP_DIR/Contents/Info.plist"
cp -R "$BIN_DIR/MDView_MDView.bundle" "$APP_DIR/Contents/Resources/"
ditto "$BIN_DIR/Sparkle.framework" "$APP_DIR/Contents/Frameworks/Sparkle.framework"
cp Assets/Sparkle.LICENSE "$APP_DIR/Contents/Resources/"
ICON_WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$ICON_WORK_DIR"' EXIT
ICON_SET="$ICON_WORK_DIR/AppIcon.iconset"
mkdir -p "$ICON_SET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$SCRIPT_DIR/Assets/AppIcon-macOS.png" \
        --out "$ICON_SET/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size * 2))" "$((size * 2))" "$SCRIPT_DIR/Assets/AppIcon-macOS.png" \
        --out "$ICON_SET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICON_SET" -o "$APP_DIR/Contents/Resources/AppIcon.icns"

printf 'APPL????' > "$APP_DIR/Contents/PkgInfo"
codesign --force --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

echo "Built $APP_DIR"
