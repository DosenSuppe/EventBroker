#!/usr/bin/env bash
# Runs the same checks as CI. Usage: bash scripts/check.sh
# Needs the tools from aftman.toml (`aftman install` or `rokit install`).
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build

# `wally install` deletes and recreates Packages/, which crashes any running
# `rojo sourcemap --watch` or `rojo serve` on the dev project (such as the one the
# Luau extension runs). So locally, only install when Packages/ is missing.
if [ -n "${CI:-}" ] || [ ! -d Packages ]; then
	echo "==> Installing Wally dependencies"
	wally install
else
	echo "==> Using the existing Packages/ (run 'wally install' yourself after changing dependencies)"
fi

echo "==> Checking formatting (stylua)"
stylua --check src

echo "==> Linting (selene)"
selene src

echo "==> Type checking (luau-lsp)"
# Roblox type definitions from the same luau-lsp version as aftman.toml, downloaded once.
luau_lsp_version=$(sed -n 's/^luau-lsp = ".*@\(.*\)"/\1/p' aftman.toml)
definitions="build/globalTypes-$luau_lsp_version.d.luau"
if [ ! -f "$definitions" ]; then
	curl -sSfL -o "$definitions" \
		"https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/$luau_lsp_version/scripts/globalTypes.d.luau"
fi
rojo sourcemap dev.project.json --output build/sourcemap.json
# --no-flags-enabled matches the editor; the CLI would otherwise enable Luau's new type solver.
luau-lsp analyze --platform=roblox --no-flags-enabled \
	--definitions:@roblox="$definitions" --sourcemap=build/sourcemap.json src

echo "==> Building the package and the dev place"
rojo build default.project.json --output build/EventBroker.rbxm
rojo build dev.project.json --output build/dev.rbxl

echo "==> Checking package contents"
bash scripts/check-package.sh

echo "==> Checking require paths"
lune run scripts/check-requires.luau build/dev.rbxl

echo "==> Running unit tests"
lune run tests/run.luau

echo "All checks passed."
