#!/bin/bash
# Baut MacPutz (Apple Silicon und Intel) und verpackt ihn:
#   build/MacPutz.app
#   dist/MacPutz-<Version>.dmg  (App + Verknüpfung zu „Programme“)
set -euo pipefail

PROJECT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT"
ARGS=(-c release --arch arm64 --arch x86_64)

echo "1/3 Baue MacPutz (Release) …"
swift build "${ARGS[@]}" 2>&1 | grep -E "error:|warning: .*deprecated|Build complete" || true
BIN="$(swift build "${ARGS[@]}" --show-bin-path)"
[ -x "$BIN/MacPutz" ] || { echo "Build fehlgeschlagen."; exit 1; }

APP="$PROJECT/build/MacPutz.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN/MacPutz" "$APP/Contents/MacOS/MacPutz"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
cp THIRD-PARTY-NOTICES.md "$APP/Contents/Resources/THIRD-PARTY-NOTICES.md"
ditto "$BIN/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"

echo "2/3 Signiere (ohne Entwicklerkonto: lokal signiert) …"
codesign --force --deep --sign - "$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"

echo "3/3 Erzeuge DMG …"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
STAGE="$PROJECT/build/dmg"
rm -rf "$STAGE" && mkdir -p "$STAGE" dist
ditto "$APP" "$STAGE/MacPutz.app"
ln -s /Applications "$STAGE/Programme"
DMG="$PROJECT/dist/MacPutz-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -volname "MacPutz $VERSION" -srcfolder "$STAGE" -ov -format ULMO "$DMG" >/dev/null
echo "Fertig: $DMG ($(du -h "$DMG" | cut -f1))"
