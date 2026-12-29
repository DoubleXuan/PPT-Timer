#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RELEASE_DIR="$ROOT_DIR/release"
APP_NAME="PPT Timer"
VERSION="2.0.1"
ARCH="$(uname -m)"
BUNDLE_ID="com.ppttimer.app"

APP_DIR="$RELEASE_DIR/mac-$ARCH/$APP_NAME.app"
DMG_PATH="$RELEASE_DIR/$APP_NAME-$VERSION-$ARCH.dmg"
ZIP_PATH="$RELEASE_DIR/$APP_NAME-$VERSION-$ARCH-mac.zip"
ICON_SRC="$ROOT_DIR/Assets/icon.png"

echo "==> Building Swift release binary ($ARCH)..."
(cd "$ROOT_DIR" && swift build -c release --product PPTTimer)

BINARY_PATH="$ROOT_DIR/.build/release/PPTTimer"
if [[ ! -f "$BINARY_PATH" ]]; then
  echo "Error: compiled binary not found at $BINARY_PATH" >&2
  exit 1
fi

echo "==> Assembling $APP_NAME.app..."
rm -rf "$APP_DIR" "$DMG_PATH" "$ZIP_PATH"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BINARY_PATH" "$APP_DIR/Contents/MacOS/PPTTimer"
strip -x "$APP_DIR/Contents/MacOS/PPTTimer"

# Generate AppIcon.icns from Assets/icon.png
if [[ -f "$ICON_SRC" ]]; then
  TMP_ICONSET="$(mktemp -d)/AppIcon.iconset"
  mkdir -p "$TMP_ICONSET"
  for size in 16 32 128 256 512; do
    double=$((size * 2))
    sips -s format png -z "$size" "$size" "$ICON_SRC" --out "$TMP_ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -s format png -z "$double" "$double" "$ICON_SRC" --out "$TMP_ICONSET/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$TMP_ICONSET" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
  rm -rf "$(dirname "$TMP_ICONSET")"
fi

cat > "$APP_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh_CN</string>
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundleExecutable</key>
  <string>PPTTimer</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$VERSION</string>
  <key>CFBundleVersion</key>
  <string>3</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSAppleEventsUsageDescription</key>
  <string>PPT Timer 需要访问 Microsoft PowerPoint 状态，以便在幻灯片放映开始或结束时自动联动计时器。</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
EOF

echo "==> Ad-hoc signing app bundle..."
codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP_DIR"

echo "==> Packaging DMG and ZIP..."
TMP_DMG_DIR="$(mktemp -d)"
cp -R "$APP_DIR" "$TMP_DMG_DIR/"
ln -s /Applications "$TMP_DMG_DIR/Applications"

hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$TMP_DMG_DIR" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_PATH" >/dev/null

rm -rf "$TMP_DMG_DIR"

ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

echo "==> Done!"
ls -lh "$DMG_PATH" "$ZIP_PATH"
du -sh "$APP_DIR"
