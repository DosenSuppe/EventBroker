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
