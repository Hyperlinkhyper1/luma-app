#!/usr/bin/env bash
# Runs a static editor method without a window: ./unity.sh Build.Windows [extra arguments]
set -u
cd "$(dirname "$0")"
UNITY="${UNITY:-/c/Program Files/Unity/Hub/Editor/$(sed -n 's/m_EditorVersion: //p' ProjectSettings/ProjectVersion.txt | tr -d '\r')/Editor/Unity.exe}"
METHOD="$1"; shift
mkdir -p Logs
LOG="Logs/${METHOD//./-}.log"
"$UNITY" -batchmode -quit -projectPath "$(pwd -W)" -buildTarget Win64 -executeMethod "$METHOD" -logFile "$LOG" "$@"
CODE=$?
grep -E "error CS|Shader error|^Exception|Exception:|^BUILD|CHECK|^SHOT|^PROBE|^BAKE|No valid Unity|Aborting batchmode" "$LOG" | sort -u | head -60
echo "exit $CODE"
exit $CODE
