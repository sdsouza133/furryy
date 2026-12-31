#!/bin/bash
# PACKS=<folder> scripts/gift.sh : builds dist/<Pet>.dmg, ready to AirDrop to another Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${PACKS:?Set PACKS to the folder that holds the pet packs}"
./scripts/bundle.sh

NAME="$(plutil -extract name raw -o - "$(find "$PACKS" -name pack.json | sort | head -1)")"
STAGE="$(mktemp -d)"
trap 'rm -r "$STAGE"' EXIT
ditto dist/Furryy.app "$STAGE/Furryy.app"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read me first.txt" <<TXT
1. Drag Furryy onto the Applications folder.
2. Open Furryy from Applications. The first time, macOS will say it could not
   check the app. Click Done.
3. Open System Settings > Privacy & Security, scroll down, click "Open Anyway".
   You only do this once.

$NAME will be waiting on your desktop.

Click or stroke to pet. Double-click for a surprise trick. Drag to carry.
Throw (drag and let go fast) for zoomies. Right-click for all the tricks, a nap, or a new size.
To have $NAME there every day: right-click > Open Furryy > Settings > Open Furryy when I log in.
To close: right-click > Quit Furryy.

Needs macOS 14 or later.
TXT
hdiutil create -quiet -ov -volname "$NAME" -srcfolder "$STAGE" -format UDZO "dist/$NAME.dmg"
echo "Built dist/$NAME.dmg"
