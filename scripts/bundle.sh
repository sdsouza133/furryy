#!/bin/bash
# Builds dist/Furryy.app: a release build wrapped as a double-clickable Mac app.
# Needs only the Swift toolchain (Xcode or the Command Line Tools).
set -euo pipefail

cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
APP="dist/Furryy.app"
ICONSET="dist/AppIcon.iconset"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Furryy"

mkdir -p dist
if [ -d "$APP" ]; then rm -r "$APP"; fi
if [ -d "$ICONSET" ]; then rm -r "$ICONSET"; fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$ICONSET"
cp "$BIN" "$APP/Contents/MacOS/Furryy"

# The icon is drawn by the app's own pet artwork.
"$BIN" --render-icon dist/icon-1024.png
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" dist/icon-1024.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" dist/icon-1024.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Furryy</string>
  <key>CFBundleDisplayName</key><string>Furryy</string>
  <key>CFBundleIdentifier</key><string>com.furryy.app</string>
  <key>CFBundleExecutable</key><string>Furryy</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.lifestyle</string>
</dict>
</plist>
PLIST

# Ad-hoc signature: fine for running on this Mac. Sharing the app with other people
# needs a Developer ID signature and notarisation (see docs/RELEASING.md).
codesign --force --sign - "$APP"
echo "Built $APP"
