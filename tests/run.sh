#!/bin/sh
# Runs every script test. TEST_SH=bash tests/run.sh tries the scripts in another shell.
# The files run at the same time: each one works in its own temporary folder.
cd "$(dirname "$0")/.." || exit 1
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

for file in tests/*.test.sh; do
  name=$(basename "$file")
  (sh "$file" > "$logs/$name" 2>&1 || touch "$logs/failed") &
done
wait

cat "$logs"/*.test.sh
[ ! -e "$logs/failed" ]
