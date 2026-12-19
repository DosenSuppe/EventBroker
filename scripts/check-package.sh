#!/usr/bin/env bash
# Fails if the Wally package would ship anything besides the library source and
# its manifest files, such as a Packages/ folder with bundled dependencies.
set -euo pipefail
cd "$(dirname "$0")/.."

allowed='^(default\.project\.json|LICENSE|README\.md|wally\.toml|src|src/.+\.luau)$'

mkdir -p build
# --list prints the files instead of writing the archive, but --output is still required.
files=$(wally package --list --output build/package.zip | tr -d '\r' | sed -e 's#\\#/#g' -e 's#^\./##')

unexpected=$(printf '%s\n' "$files" | grep -Ev "$allowed" || true)
if [ -n "$unexpected" ]; then
	echo "The Wally package would include files it shouldn't:" >&2
	printf '%s\n' "$unexpected" | sed 's/^/  /' >&2
	echo "Check the include/exclude lists in wally.toml." >&2
	exit 1
fi

if ! printf '%s\n' "$files" | grep -qx 'src/init.luau'; then
	echo "The Wally package is missing src/init.luau." >&2
	exit 1
fi

echo "Package contents OK: $(printf '%s\n' "$files" | grep -c .) entries."
