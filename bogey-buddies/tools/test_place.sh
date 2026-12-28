#!/usr/bin/env bash
# Builds the place that the game tests run: our real scripts on the small courses in tests/content.
# Usage: tools/test_place.sh           (writes build/test_place.json)
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
node -e '
	const fs = require("fs")
	const project = JSON.parse(fs.readFileSync("default.project.json", "utf8"))
	const walk = (node) => {
		for (const [key, value] of Object.entries(node)) {
			if (key === "$path") {
				const path = typeof value === "string" ? value : value.optional
				const swapped = path.replace(/^assets\//, "tests/content/")
				node[key] = "../" + swapped
			} else if (value && typeof value === "object" && !Array.isArray(value)) walk(value)
		}
	}
	walk(project.tree)
	fs.writeFileSync("build/test.project.json", JSON.stringify(project, null, 1))
'
rojo build build/test.project.json -o build/test_place.rbxl >/dev/null
lune run tools/place_to_json.luau build/test_place.rbxl build/test_place.json
