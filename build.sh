#!/bin/sh
# Builds build/Watschel.app, signed for running without an Apple Developer account.
set -eu
cd "$(dirname "$0")"

swift build -c release
app=build/Watschel.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/Watschel" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp -R Resources/Sounds Resources/AppIcon.icns "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app"
