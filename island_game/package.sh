#!/usr/bin/env bash
# Packs the built game and tells luma about it: ./package.sh
# Writes Build/heirloom-island-<version>-windows-x64.zip and the size and hash of it in heirloom_release.dart.
# After that the zip has to be put on a GitHub release tagged heirloom-island-v<version>, not marked as the latest:
# luma's own updater looks at the latest release.
set -e
cd "$(dirname "$0")"
VERSION=$(sed -n 's/^  *bundleVersion: *//p' ProjectSettings/ProjectSettings.asset | tr -d '\r')
NAME="heirloom-island-$VERSION-windows-x64.zip"
DART=../lib/features/plugins/installed/heirloom_island/logic/heirloom_release.dart
[ -d Assets/Resources/Sounds ] || { echo "No sounds: run node sounds.mjs first"; exit 1; }
FROM="${HEIRLOOM_BUILD:-Build/HeirloomIsland}"
cat > "$FROM/Licences.txt" <<TEXT
Fonts: Outfit and Nothing You Could Do, under the SIL Open Font License 1.1, below.

Sound effects, from the Unity Asset Store:
- FREE Casual Game SFX Pack, by Dustyroom
- Nature Sound FX, by lumino
- Vehicle - Essentials, by NoxSound
- Free Sound Effects Pack Starter - All categories, by Olivier Girardot
- i6 German - Free Engine Sound Pack, by Skril Studio
$([ -d Assets/Resources/Music ] && echo "- $(cat Library/SoundPacks/music.txt) (music)")

TEXT
cat Assets/Resources/Fonts/*-OFL.txt >> "$FROM/Licences.txt"
rm -f "Build/$NAME"
(ZIP="$(pwd -W)/Build/$NAME" && cd "$FROM" && /c/Windows/System32/tar.exe -a -c -f "$ZIP" $(ls | grep -v DoNotShip))
BYTES=$(stat -c %s "Build/$NAME")
HASH=$(sha256sum "Build/$NAME" | cut -d' ' -f1)
URL="https://github.com/Hyperlinkhyper1/luma-app/releases/download/heirloom-island-v$VERSION/$NAME"
sed -i "s|^  version: .*|  version: '$VERSION',|; s|^  bytes: .*|  bytes: $BYTES,|; s|^  sha256: .*|  sha256: '$HASH',|" "$DART"
node -e "
const fs = require('fs'), f = '$DART';
fs.writeFileSync(f, fs.readFileSync(f, 'utf8').replace(/  url:[^,]*,/, \"  url:\\n      '$URL',\"));"
echo "$NAME: $((BYTES / 1000000)) MB, $HASH"
