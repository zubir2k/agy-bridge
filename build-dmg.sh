#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$ROOT_DIR/AgyAssistBridge.app"
DMG_STAGING="$ROOT_DIR/.dmg-staging"
DMG_OUT="$ROOT_DIR/AgyAssistBridge-macos.dmg"

rm -rf "$APP_DIR" "$DMG_STAGING" "$DMG_OUT"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

# Compile universal (arm64 + x86_64) macOS menu bar binary
swiftc -O -target arm64-apple-macosx12.0 "$ROOT_DIR/tray/mac/AgyAssistBridge.swift" -o "$APP_DIR/Contents/MacOS/AgyAssistBridge-arm64"
swiftc -O -target x86_64-apple-macosx12.0 "$ROOT_DIR/tray/mac/AgyAssistBridge.swift" -o "$APP_DIR/Contents/MacOS/AgyAssistBridge-x86_64"
lipo -create "$APP_DIR/Contents/MacOS/AgyAssistBridge-arm64" "$APP_DIR/Contents/MacOS/AgyAssistBridge-x86_64" -output "$APP_DIR/Contents/MacOS/AgyAssistBridge"
rm -f "$APP_DIR/Contents/MacOS/AgyAssistBridge-arm64" "$APP_DIR/Contents/MacOS/AgyAssistBridge-x86_64"

cp "$ROOT_DIR/tray/mac/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ROOT_DIR/server.mjs" "$ROOT_DIR/package.json" "$APP_DIR/Contents/Resources/"

# Build AppIcon.icns from tray/icon.png if available
if [ -f "$ROOT_DIR/tray/icon.png" ]; then
  ICONSET="$ROOT_DIR/AppIcon.iconset"
  rm -rf "$ICONSET"
  mkdir -p "$ICONSET"
  sips -z 16 16     "$ROOT_DIR/tray/icon.png" --out "$ICONSET/icon_16x16.png" >/dev/null
  sips -z 32 32     "$ROOT_DIR/tray/icon.png" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
  sips -z 32 32     "$ROOT_DIR/tray/icon.png" --out "$ICONSET/icon_32x32.png" >/dev/null
  sips -z 64 64     "$ROOT_DIR/tray/icon.png" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
  sips -z 128 128   "$ROOT_DIR/tray/icon.png" --out "$ICONSET/icon_128x128.png" >/dev/null
  sips -z 256 256   "$ROOT_DIR/tray/icon.png" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
  sips -z 256 256   "$ROOT_DIR/tray/icon.png" --out "$ICONSET/icon_256x256.png" >/dev/null
  cp "$ROOT_DIR/tray/icon.png" "$ICONSET/icon_256x256@2x.png"
  iconutil -c icns "$ICONSET" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
  rm -rf "$ICONSET"
fi

# Ad-hoc sign so macOS Gatekeeper handles the bundle cleanly
codesign --force --deep --sign - "$APP_DIR" || true

# Package .dmg with Applications symlink
mkdir -p "$DMG_STAGING"
cp -R "$APP_DIR" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"
hdiutil create -volname "Antigravity Assist Bridge" -srcfolder "$DMG_STAGING" -ov -format UDZO "$DMG_OUT"
rm -rf "$DMG_STAGING"

echo "Built $DMG_OUT"
