#!/bin/sh
# Builds build/Watschel.app, signed for running without an Apple Developer account.
# VERSION=1.2.0 ./build.sh overrides the version in Info.plist.
set -eu
cd "$(dirname "$0")"

swift build -c release
app=build/Watschel.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
bin=$(swift build -c release --show-bin-path)
cp "$bin/Watschel" "$app/Contents/MacOS/"
ditto "$bin/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
cp Resources/Info.plist "$app/Contents/"
if [ -n "${VERSION:-}" ]; then
    plutil -replace CFBundleShortVersionString -string "$VERSION" "$app/Contents/Info.plist"
    plutil -replace CFBundleVersion -string "$VERSION" "$app/Contents/Info.plist"
fi
cp -R Resources/Sounds Resources/AppIcon.icns "$app/Contents/Resources/"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
echo "Built $app"
