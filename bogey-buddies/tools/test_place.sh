#!/usr/bin/env bash
# Builds the place that the game tests run: our real scripts on the small courses in tests/content.
#   tools/test_place.sh                      writes build/test_place.json, which the tests load by themselves
#   tools/test_place.sh /tmp/me/place.json   somewhere else; then run tests with TEST_PLACE=/tmp/me/place.json
#   tools/test_place.sh --real [file]        the same with the real courses from assets/ (build/real_place.json)
set -euo pipefail
OUT=""
CONTENT="tests/content"
DEFAULT="build/test_place.json"
for argument in "$@"; do
	case "$argument" in
		--real) CONTENT="assets"; DEFAULT="build/real_place.json" ;;
		/*) OUT="$argument" ;;
		*) OUT="$PWD/$argument" ;;
	esac
done
cd "$(dirname "$0")/.."
OUT="${OUT:-$PWD/$DEFAULT}"
mkdir -p "$(dirname "$OUT")"
WORK="$(mktemp -d "${OUT%/*}/.place.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

node -e '
	const fs = require("fs")
	const [content, target] = process.argv.slice(1)
	const project = JSON.parse(fs.readFileSync("default.project.json", "utf8"))
	const absolute = (path) => process.cwd() + "/" + path.replace(/^assets\//, content + "/")
	const walk = (node) => {
		for (const [key, value] of Object.entries(node)) {
			if (key === "$path") {
				if (typeof value === "string") node[key] = absolute(value)
				else value.optional = absolute(value.optional)
			} else if (value && typeof value === "object" && !Array.isArray(value)) walk(value)
		}
	}
	walk(project.tree)
	fs.writeFileSync(target, JSON.stringify(project, null, 1))
' "$CONTENT" "$WORK/place.project.json"
rojo build "$WORK/place.project.json" -o "$WORK/place.rbxl" >/dev/null
lune run tools/place_to_json.luau "$WORK/place.rbxl" "$WORK/place.json"
mv "$WORK/place.json" "$OUT"
