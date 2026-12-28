#!/usr/bin/env bash
# Runs every check: formatting, types, lint, tests. Usage: [JOBS=3] tools/check.sh [quick]
# Several test files run at the same time (JOBS, by default half as many as the computer has cores; each can take 1 GB).
# Tools are found on PATH; tools/setup.sh installs them.
set -uo pipefail
cd "$(dirname "$0")/.."

ROBLOX_TYPES="${ROBLOX_TYPES:-${XDG_CACHE_HOME:-$HOME/.cache}/bogey-buddies/globalTypes.d.luau}"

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

spec() {
	local name log
	name="$(basename "$1" .spec.luau)"
	log="build/tests/$name.log"
	if rosim "$1" >"$log" 2>&1; then
		printf '  ok    %s tests\n' "$name"
	else
		printf '  FAIL  %s tests\n%s\n' "$name" "$(grep -v '^  ok ' "$log")"
		return 1
	fi
}
export -f spec

mkdir -p build/tests
step "format" stylua --check src tests sim tools
step "types" types
step "lint" selene --quiet src
if [ "${1:-}" != "quick" ]; then
	step "build" tools/build.sh build/check.rbxl
	step "test place" tools/test_place.sh
	step "real courses" tools/test_place.sh --real
	step "renderer looks" node --test tools/render/looks.test.mjs
	# The largest files first, so that no long one is left over at the end.
	ls -S tests/*.spec.luau | xargs -P "${JOBS:-$(((($(nproc 2>/dev/null || sysctl -n hw.ncpu)) + 1) / 2))}" -I{} bash -c 'spec "$1"' _ {} || failed=1
fi
exit $failed
