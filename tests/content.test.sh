#!/bin/sh
# Checks the parts of the skill's text that other parts rely on.
. "$(dirname "$0")/lib.sh"

REVIEWER="$SKILL/agents/reviewer.md"

count() { grep -cxF -- "$2" "$1"; }

reviewer_has_every_category() {
  text=$(cat "$REVIEWER")
  for name in Requirements Correctness Security Performance 'Data & compatibility' Tests 'Code quality'; do
    assert_has "$text" "### $name"
  done
}

reviewer_has_method_markers() {
  assert_eq "$(count "$REVIEWER" '<!-- method:start -->')" 1
  assert_eq "$(count "$REVIEWER" '<!-- method:end -->')" 1
}

reviewer_cannot_edit() {
  tools=$(grep '^tools:' "$REVIEWER")
  assert_match "$tools" 'Read'
  assert_not "$tools" Edit
  assert_not "$tools" Write
}

no_framework_is_named() {
  found=$(grep -riwnE 'laravel|eloquent|django|rails|react|vue|spring|symfony' \
    "$SKILL/SKILL.md" "$SKILL/agents")
  assert_eq "$found" ""
}

versions_match() {
  manifest=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$SKILL/.claude-plugin/plugin.json")
  assert_eq "$manifest" "$(cat "$SKILL/VERSION")"
}

for test in reviewer_has_every_category reviewer_has_method_markers reviewer_cannot_edit \
  no_framework_is_named versions_match; do
  t $test
done
finish
