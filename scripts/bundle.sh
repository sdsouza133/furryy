#!/bin/bash
# Builds dist/Furryy.app: a release build wrapped as a double-clickable Mac app.
# Needs only the Swift toolchain (Xcode or the Command Line Tools).
set -euo pipefail

cd "$(dirname "$0")/.."
VERSION="${VERSION:-0.1.0}"
APP="dist/Furryy.app"
ICONSET="dist/AppIcon.iconset"

# One app for both Apple chip and Intel Macs. Built one after the other because the
# Command Line Tools cannot build both at once.
SLICES=()
for arch in arm64 x86_64; do
  swift build -c release --triple "$arch-apple-macosx14.0"
  SLICES+=("$(swift build -c release --triple "$arch-apple-macosx14.0" --show-bin-path)/Furryy")
done

mkdir -p dist
if [ -d "$APP" ]; then rm -r "$APP"; fi
if [ -d "$ICONSET" ]; then rm -r "$ICONSET"; fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$ICONSET"
BIN="$APP/Contents/MacOS/Furryy"
lipo -create "${SLICES[@]}" -output "$BIN"

# PACKS=<folder> builds pets with their own animations into the app (docs/PET-PACKS.md).
# The first one becomes the app icon and is already home when the app first opens.
ICON_ARGS=()
if [ -n "${PACKS:-}" ]; then
  cp -R "$PACKS" "$APP/Contents/Resources/Packs"
  POSTER="$(find -L "$PACKS" -name poster.png | sort | head -1)"
  MANIFEST="$(dirname "$POSTER")/pack.json"
  # iconX and iconY in pack.json say where the face is, from 0 to 1. Both are optional.
  ICON_ARGS=("$POSTER"
    "$(plutil -extract iconX raw -o - "$MANIFEST" 2>/dev/null || true)"
    "$(plutil -extract iconY raw -o - "$MANIFEST" 2>/dev/null || true)")
fi

# The icon is drawn by the app's own pet artwork.
"$BIN" --render-icon dist/icon-1024.png ${ICON_ARGS[@]+"${ICON_ARGS[@]}"}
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
