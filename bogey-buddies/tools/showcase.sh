#!/usr/bin/env bash
# Makes assets/showcase.rbxm: the hole that stands in the world while the place is open in Studio and nobody plays.
# The server removes it when the game starts. Usage: tools/showcase.sh [hole]
set -euo pipefail
cd "$(dirname "$0")/.."
export SHOWCASE_HOLE="${1:-clover_1}" SHOWCASE_OUT="$PWD/build/showcase.json" TEST_PLACE="$PWD/build/real_place.json"
tools/test_place.sh --real "$TEST_PLACE"
rosim tools/showcase/scene.luau
lune run tools/showcase/to_model.luau "$SHOWCASE_OUT" assets/showcase.rbxm
