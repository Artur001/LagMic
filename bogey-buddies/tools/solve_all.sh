#!/usr/bin/env bash
# Checks many holes at once, three at a time. Usage: tools/solve_all.sh [course or hole ...] [--quick] [--write] [--seed n]
# "tools/solve_all.sh clover --write" takes all holes whose name begins with clover, without a name it takes all.
# Prints one line per hole; the full reports are in build/solver/<hole>.txt. Exit code 1 when a hole has errors.
set -uo pipefail
cd "$(dirname "$0")/.."

names=()
options=()
while [ $# -gt 0 ]; do
	case "$1" in
		--seed) options+=("$1" "${2:?--seed needs a value}"); shift ;;
		--*) options+=("$1") ;;
		*) names+=("$1") ;;
	esac
	shift
done

shopt -s nullglob
files=()
for name in "${names[@]:-}"; do
	files+=(assets/holes/"$name"*.json)
done
[ ${#files[@]} -gt 0 ] || { echo "solve_all: no hole files found in assets/holes" >&2; exit 2; }

mkdir -p build/solver
printf '%s\0' "${files[@]}" | sort -zuV |
	xargs -0 -P 3 -n 1 nice rosim tools/solve.luau --out build/solver "${options[@]}" || exit 1
