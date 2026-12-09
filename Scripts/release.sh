#!/bin/bash
# Veröffentlicht eine neue Version von MacPutz – alles in einem Schritt:
#
#   Scripts/release.sh 1.1 notes.md
#
# notes.md ist eine kurze Markdown-Liste mit den Neuerungen (erste Zeile ohne „-“ = Überschrift).
# Das Skript
#   1. setzt Version und Build-Nummer in Resources/Info.plist (1.1 → Build 110),
#   2. baut die App und die DMG (Scripts/package-app.sh),
#   3. signiert die DMG mit dem EdDSA-Schlüssel aus dem Schlüsselbund (Konto „de.pascallupo.MacPutz“),
#   4. trägt die Version oben in appcast.xml ein,
#   5. committet, pusht und legt das GitHub-Release v<Version> mit der DMG an.
# Installierte Apps finden das Update danach von selbst (Sparkle prüft täglich).
set -euo pipefail

VERSION="${1:?Version angeben, z. B. 1.1}"
NOTES="${2:?Datei mit Release-Notizen (Markdown) angeben}"
PROJECT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT"
[ -f "$NOTES" ] || { echo "Fehlt: $NOTES"; exit 1; }
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || { echo "Version im Format 1.1 oder 1.1.1 angeben"; exit 1; }

IFS=. read -r MAJ MIN PAT <<< "$VERSION"
BUILD=$(( MAJ * 100 + MIN * 10 + ${PAT:-0} ))
PLIST=Resources/Info.plist
OLD_BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$PLIST")
if grep -q "<sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>" appcast.xml 2>/dev/null; then
  echo "Version $VERSION ist schon veröffentlicht."; exit 1
fi
if [ "$BUILD" -le "$OLD_BUILD" ] && grep -q "<sparkle:version>" appcast.xml 2>/dev/null; then
  echo "Build $BUILD ist nicht größer als $OLD_BUILD – höhere Version wählen."; exit 1
fi
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$PLIST"

Scripts/package-app.sh
DMG="dist/MacPutz-$VERSION.dmg"

SIGN_UPDATE="$(find .build/artifacts -path "*Sparkle/bin/sign_update" -type f | head -1)"
[ -x "$SIGN_UPDATE" ] || { echo "sign_update nicht gefunden"; exit 1; }
SIGNATURE=$("$SIGN_UPDATE" --account de.pascallupo.MacPutz "$DMG")

python3 - appcast.xml "$VERSION" "$BUILD" "$SIGNATURE" "$NOTES" <<'PY'
import html, re, sys
from email.utils import formatdate
path, version, build, signature, notes_path = sys.argv[1:]
items, paragraphs = [], []
for line in open(notes_path, encoding="utf-8").read().splitlines():
    line = line.strip()
    if not line:
        continue
    is_item = re.match(r"^[-*]\s+", line) is not None
    text = html.escape(re.sub(r"^[-*#]+\s+", "", line))
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", text)
    text = re.sub(r"`(.+?)`", r"<code>\1</code>", text)
    (items if is_item else paragraphs).append(text)
body = "".join(f"<p>{p}</p>" for p in paragraphs) + ("<ul>" + "".join(f"<li>{i}</li>" for i in items) + "</ul>" if items else "")
url = f"https://github.com/Pascal12892/MacPutz/releases/download/v{version}/MacPutz-{version}.dmg"
item = f"""    <item>
      <title>MacPutz {version}</title>
      <pubDate>{formatdate(localtime=False, usegmt=True)}</pubDate>
      <sparkle:version>{build}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <description><![CDATA[{body}]]></description>
      <enclosure url="{url}" type="application/octet-stream" {signature} />
    </item>
"""
xml = open(path, encoding="utf-8").read()
marker = "    <language>de</language>\n"
xml = xml.replace(marker, marker + item, 1)
open(path, "w", encoding="utf-8").write(xml)
print(f"appcast.xml: MacPutz {version} (Build {build}) eingetragen")
PY

git add -A
git commit -m "MacPutz $VERSION"
git tag "v$VERSION"
git push origin HEAD --tags
gh release create "v$VERSION" "$DMG" --title "MacPutz $VERSION" --notes-file "$NOTES"
echo "Veröffentlicht: MacPutz $VERSION"
