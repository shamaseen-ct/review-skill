#!/bin/sh
# Copies the plugin with another review method, to compare the two.
#   tests/make-variant.sh <new folder>
set -e

root=$(cd "$(dirname "$0")/.." && pwd)
out=${1:?Usage: make-variant.sh <new folder>}
[ ! -e "$out" ] || { echo "$out already exists" >&2; exit 1; }

cp -R "$root/senior-review" "$out"
awk -v method="$root/tests/variants/diff-first.md" '
  /<!-- method:start -->/ {
    print
    while ((getline line < method) > 0) print line
    skip = 1
  }
  /<!-- method:end -->/ { skip = 0 }
  !skip { print }
' "$root/senior-review/agents/reviewer.md" > "$out/agents/reviewer.md"
echo "$out"
