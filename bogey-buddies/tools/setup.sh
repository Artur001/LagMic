#!/usr/bin/env bash
# Installs what is needed to change the game (Linux, macOS, or Windows with WSL). Nothing here is needed to just open,
# play or publish it: for that see docs/SETUP.md.
#   tools/setup.sh          everything for code: rojo, lune, stylua, selene, luau-lsp, rosim (built from source)
#   tools/setup.sh content  additionally the Python packages of the course kit and the browser that draws pictures
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/bogey-buddies"
BIN="${BIN:-$HOME/.local/bin}"
mkdir -p "$CACHE" "$BIN"

have() { command -v "$1" >/dev/null 2>&1; }
need() { have "$1" || { echo "Please install $1 first ($2)."; exit 1; }; }

need git "https://git-scm.com"
need cargo "https://rustup.rs"
need cmake "https://cmake.org"
need ninja "https://ninja-build.org"
need node "https://nodejs.org"

# Versions the project was made with.
have rojo || cargo install rojo --version 7.8.1 --locked
have lune || cargo install lune --version 0.11.2 --locked
have stylua || cargo install stylua --version 2.7.0 --locked --features luau
have selene || cargo install selene --version 0.33.0 --locked

LUAU=0.751
LUAU_LSP=1.71.0
ROBLOX_TYPES=e9088064488d411ba20a41a17ac349fbcc86135e # the types of the Roblox API as of 25 December 2026, from luau-lsp

# rosim: our headless stand-in for Roblox, built with the official Luau sources.
[ -d "$CACHE/luau" ] || git clone --quiet --depth 1 --branch "$LUAU" https://github.com/luau-lang/luau "$CACHE/luau"
cmake -G Ninja -DCMAKE_BUILD_TYPE=Release -DLUAU_DIR="$CACHE/luau" -S "$ROOT/sim/host" -B "$CACHE/rosim"
ninja -C "$CACHE/rosim" rosim
cp "$CACHE/rosim/rosim" "$BIN/rosim.new" && mv "$BIN/rosim.new" "$BIN/rosim"

# Type checker and the Roblox API types.
if ! have luau-lsp; then
	[ -d "$CACHE/luau-lsp" ] || git clone --quiet --depth 1 --branch "$LUAU_LSP" --recurse-submodules \
		https://github.com/JohnnyMorganz/luau-lsp "$CACHE/luau-lsp"
	cmake -G Ninja -DCMAKE_BUILD_TYPE=Release -S "$CACHE/luau-lsp" -B "$CACHE/luau-lsp/build"
	ninja -C "$CACHE/luau-lsp/build" Luau.LanguageServer.CLI
	cp "$CACHE/luau-lsp/build/luau-lsp" "$BIN/luau-lsp"
fi
[ -f "$CACHE/globalTypes.d.luau" ] || curl -fsSL -o "$CACHE/globalTypes.d.luau" \
	"https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/$ROBLOX_TYPES/scripts/globalTypes.d.luau"

if [ "${1:-}" = "content" ]; then
	need python3 "https://python.org, version 3.13"
	need npm "https://nodejs.org"
	python3 -m venv "$CACHE/venv"
	"$CACHE/venv/bin/pip" install -r content/requirements.txt
	(cd tools/render && npm ci && npx playwright install chromium)
	echo "Python for the course kit: $CACHE/venv/bin/python"
fi
case ":$PATH:" in *":$BIN:"*) ;; *) echo "Add $BIN to your PATH." ;; esac
echo "Ready. Try: tools/check.sh quick"
