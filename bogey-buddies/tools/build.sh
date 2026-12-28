#!/usr/bin/env bash
# Builds the place file that is opened in Roblox Studio. Usage: tools/build.sh [output.rbxl]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-BogeyBuddies.rbxl}"
rojo build default.project.json -o "$OUT"
# Rojo leaves out some settings without a word; this compares the file with the project.
lune run tools/verify_place.luau default.project.json "$OUT" tools/lost_props.json
ls -lh "$OUT" | awk '{ print $9 ": " $5 }'
