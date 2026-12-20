#!/usr/bin/env bash
# Called by semantic-release (see .releaserc.json) once it knows the next version,
# before it creates the git tag. If publishing fails, no tag is created and the
# release can simply be re-run.
#
# Usage: bash scripts/release.sh <version> <branch>
set -euo pipefail
cd "$(dirname "$0")/.."

version="$1"
branch="$2"

# Stamp the version into the package manifest. Only the CI checkout is changed;
# the tag is the source of truth, so the bump is never committed.
sed -i.bak -E "s/^version = \".*\"/version = \"$version\"/" wally.toml
rm wally.toml.bak
if ! grep -qx "version = \"$version\"" wally.toml; then
	echo "Could not set version $version in wally.toml." >&2
	exit 1
fi

bash scripts/check-package.sh

if [ "$branch" = "main" ]; then
	echo "Publishing dosensuppe/eventbroker@$version to Wally."
	# `wally publish` exits with 0 even when the registry rejects the upload (it only
	# prints "Error: ..."), so look for its success message instead of the exit code.
	output=$(wally publish 2>&1) || true
	printf '%s\n' "$output"
	if ! grep -q "Package published successfully" <<<"$output"; then
		echo "wally publish failed, so no tag or release will be created." >&2
		exit 1
	fi
else
	echo "Prerelease $version on $branch: tagged only, not published to Wally."
fi
