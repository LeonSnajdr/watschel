#!/bin/sh
# Fills dist/ with everything a GitHub release needs: DMG, update archive and appcast.
# Needs VERSION and SPARKLE_PRIVATE_KEY. The release workflow calls it for every v* tag.
set -eu
cd "$(dirname "$0")"

./build.sh
rm -rf dist
mkdir -p dist build/dmg

ditto -c -k --keepParent build/Watschel.app dist/Watschel.zip
cp release-notes.txt dist/Watschel.txt
printf '%s' "$SPARKLE_PRIVATE_KEY" | .build/artifacts/sparkle/Sparkle/bin/generate_appcast --ed-key-file - \
    --embed-release-notes --download-url-prefix "https://github.com/LeonSnajdr/watschel/releases/download/v$VERSION/" dist
rm dist/Watschel.txt

rm -rf build/dmg/*
ditto build/Watschel.app build/dmg/Watschel.app
ln -s /Applications build/dmg/Programme
hdiutil create -volname Watschel -srcfolder build/dmg -format UDZO -ov dist/Watschel.dmg
