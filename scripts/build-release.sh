#!/bin/sh
# Writes senior-review.tar.gz, the file people download.
#   scripts/build-release.sh [folder]   default: dist/
set -e

root=$(cd "$(dirname "$0")/.." && pwd)
out=${1:-$root/dist}
version=$(cat "$root/senior-review/VERSION")
if ! grep -qF "\"version\": \"$version\"" "$root/senior-review/.claude-plugin/plugin.json"; then
  echo "VERSION and plugin.json have different versions" >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
sh "$root/senior-review/update.sh" --from "$root/senior-review" --to "$tmp/senior-review"
cp "$root/LICENSE" "$tmp/senior-review/"
mkdir -p "$out"
# COPYFILE_DISABLE keeps macOS from adding its own hidden files.
COPYFILE_DISABLE=1 tar -czf "$out/senior-review.tar.gz" -C "$tmp" senior-review
echo "$out/senior-review.tar.gz ($version)"
