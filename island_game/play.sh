#!/usr/bin/env bash
# Lets the built game play itself without a window: ./play.sh <name> [island 0-5] [language] [from]
# With "from" it goes on instead of starting anew: from a chapter, such as arrival, or from a saved game's file.
# Pictures, the result and any errors land in Shots/<name>.
cd "$(dirname "$0")"
OUT="$(pwd -W)/Shots/$1"
rm -rf "Shots/$1"; mkdir -p "Shots/$1/saves"
SHAPES=(moonbay heartwater twinbanks threestreams longtail lagoon)
if [ -f "$4" ]; then cp "$4" "Shots/$1/saves/island.json"; elif [ -n "$4" ]; then echo "{\"name\":\"Robin\",\"islandName\":\"Test Isle\",\"shape\":\"${SHAPES[${2:-0}]}\",\"chapter\":\"$4\",\"coins\":12}" > "Shots/$1/saves/island.json"; fi
timeout "${LIMIT:-170}" "${HEIRLOOM_BUILD:-Build/HeirloomIsland}"/HeirloomIsland.exe -batchmode -autoplay "$OUT" -saves "$OUT/saves" -island "${2:-0}" -lang "${3:-en}" -logFile "$OUT/player.log" > /dev/null
CODE=$?
cat "Shots/$1/result.txt" 2>/dev/null
[ -f "Shots/$1/errors.txt" ] && { echo "ERRORS:"; head -c 2500 "Shots/$1/errors.txt"; }
echo "$1: exit $CODE, pictures: $(ls Shots/$1/*.jpg 2>/dev/null | wc -l)"
exit $CODE
