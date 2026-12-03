#!/bin/zsh
# Builds RudCleanApp and packs it into build/RudCleanApp.dmg (drag-to-Applications layout).
set -euo pipefail
cd "$(dirname "$0")"
./build.sh

STAGE=build/dmg
rm -rf "$STAGE" build/RudCleanApp.dmg
mkdir -p "$STAGE"
cp -R build/RudCleanApp.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read Me First.txt" <<'TXT'
RudCleanApp for macOS 14 (Sonoma) or later. Apple silicon and Intel.

Install
1. Drag RudCleanApp onto the Applications folder.
2. Open RudCleanApp. macOS says it can't verify the developer, because the app
   isn't notarized by Apple. Click Done (not Move to Trash).
3. Open System Settings > Privacy & Security, scroll down, click "Open Anyway"
   next to RudCleanApp, and confirm. You only do this once.

Optional: to let it find and clear browser data, turn RudCleanApp on under
System Settings > Privacy & Security > Full Disk Access.
TXT

hdiutil create -volname RudCleanApp -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov build/RudCleanApp.dmg
codesign --force --sign - build/RudCleanApp.dmg
echo "DMG: $PWD/build/RudCleanApp.dmg"
