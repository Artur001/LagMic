#!/usr/bin/env bash
# Runs every check: formatting, types, lint, tests. Usage: tools/check.sh [quick]
# Tools are found on PATH; tools/setup.sh installs them.
set -uo pipefail
cd "$(dirname "$0")/.."

ROBLOX_TYPES="${ROBLOX_TYPES:-${XDG_CACHE_HOME:-$HOME/.cache}/bogey-buddies/globalTypes.d.luau}"
[ -f "$ROBLOX_TYPES" ] || ROBLOX_TYPES=/home/user/roblox/luau-lsp/scripts/globalTypes.d.luau

failed=0
step() {
	local name="$1"
	shift
	local out
	if out="$("$@" 2>&1)"; then
		printf '  ok    %s\n' "$name"
	else
		printf '  FAIL  %s\n%s\n' "$name" "$out"
		failed=1
	fi
}

types() {
	rojo sourcemap default.project.json --include-non-scripts -o build/sourcemap.json >/dev/null || return 1
	local out
	out="$(luau-lsp analyze --definitions=@roblox="$ROBLOX_TYPES" --definitions=@vector=types/vector.d.luau \
		--sourcemap=build/sourcemap.json --base-luaurc=.luaurc src 2>&1 | grep -v '^\[')"
	[ -z "$out" ] || { echo "$out"; return 1; }
}

mkdir -p build
step "format" stylua --check src tests sim tools
step "types" types
step "lint" selene --quiet src
if [ "${1:-}" != "quick" ]; then
	step "build" tools/build.sh build/check.rbxl
	step "test place" tools/test_place.sh
	step "real courses" tools/test_place.sh --real
	for spec in tests/*.spec.luau; do
		step "$(basename "$spec" .spec.luau) tests" rosim "$spec"
	done
fi
exit $failed
