#!/usr/bin/env bash
# Makes the game's 3D models with Blender: ./models.sh [file or model name ...]
# The shapes are in models/*.py and the GLB files land in Glb/. Files are made next to each other, so all of it takes a minute.
cd "$(dirname "$0")"
BLENDER="${BLENDER:-/c/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe}"
run() { "$BLENDER" -b --factory-startup -P models/make.py -- "$@" 2>&1 | grep -E "^GLB|Error|error|^  File.*models|FAILED"; }
if [ $# -gt 0 ]; then run "$@"; else for f in nature home town harbour camp people; do run $f & done; wait; fi
