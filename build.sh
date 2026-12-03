#!/bin/zsh
# Builds RudCleanApp.app into ./build. Runs the core self-check first.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build

swiftc -swift-version 5 Sources/Core.swift Sources/System.swift checks/main.swift -o build/check
build/check

APP=build/RudCleanApp.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# Universal binary: Apple silicon and Intel.
for arch in arm64 x86_64; do
    swiftc -swift-version 5 -O -parse-as-library -target $arch-apple-macos14.0 \
        Sources/*.swift Sources/UI/*.swift -o build/RudCleanApp-$arch
done
lipo -create build/RudCleanApp-arm64 build/RudCleanApp-x86_64 -output "$APP/Contents/MacOS/RudCleanApp"
cp Info.plist "$APP/Contents/"

rm -rf build/AppIcon.iconset
swift icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$APP"
echo "Built $PWD/$APP"
