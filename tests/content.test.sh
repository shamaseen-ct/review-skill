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

skill_stays_short() {
  size=$(wc -l < "$SKILL/SKILL.md" | tr -d ' ')
  if [ "$size" -lt 300 ]; then pass; else fail "SKILL.md has $size lines"; fi
}

limits_are_stated_once() {
  assert_eq "$(grep -c '800' "$SKILL/SKILL.md")" 1
  assert_eq "$(grep -c '800' "$REVIEWER")" 0
}

skill_shows_both_tables() {
  assert_eq "$(count "$SKILL/SKILL.md" '| Priority | Category | Description | Size | Verdict |')" 2
  assert_eq "$(count "$SKILL/SKILL.md" '### Main')" 1
  assert_eq "$(count "$SKILL/SKILL.md" '### Out of scope')" 1
}

# The skill writes the brief and reads the findings, so both files must use
# the same words.
brief_and_findings_match() {
  for key in ROLE TASK WORKFLOWS 'ENTRY POINTS' ROOT DIFF HEAD CATEGORIES LIMITS 'PROJECT RULES' EARLIER; do
    assert_match "$(cat "$SKILL/SKILL.md")" "^$key: "
    assert_match "$(cat "$REVIEWER")" "^\\| \`$key\` \\|"
  done
  for key in 'NOT REVIEWED' SPLIT caused_by_change belongs_to_task; do
    assert_match "$(cat "$SKILL/SKILL.md")" "$key"
    assert_match "$(cat "$REVIEWER")" "^$key: "
  done
}

# The comparison is only fair if nothing but the method differs.
variant_changes_only_the_method() {
  "$TEST_SH" "$REPO_ROOT/tests/make-variant.sh" "$WORK/variant" > /dev/null
  assert_eq "$?" 0
  assert_eq "$(diff -rq "$SKILL" "$WORK/variant" | grep -c '')" 1
  outside='/method:start/,/method:end/d'
  assert_eq "$(sed "$outside" "$WORK/variant/agents/reviewer.md")" "$(sed "$outside" "$REVIEWER")"
  assert_has "$(cat "$WORK/variant/agents/reviewer.md")" "$(sed -n 3p "$REPO_ROOT/tests/variants/diff-first.md")"
  assert_not "$(sed -n '/method:start/,/method:end/p' "$WORK/variant/agents/reviewer.md")" "entry point"
}

# install.test.sh runs these lines, so the README has to show the same ones.
readme_shows_the_tested_lines() {
  for line in '"review:update": "sh .claude/skills/senior-review/update.sh"' '"post-update-cmd": ["@review:update"]' \
    '"postinstall": "[ ! -f .claude/skills/senior-review/update.sh ] || sh .claude/skills/senior-review/update.sh"'; do
    assert_eq "$(grep -cF -- "$line" "$REPO_ROOT/README.md" | sed 's/[1-9][0-9]*/shown/')" shown
    assert_eq "$(grep -cF -- "$line" "$REPO_ROOT/tests/install.test.sh" | sed 's/[1-9][0-9]*/tested/')" tested
  done
}

versions_match() {
  manifest=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$SKILL/.claude-plugin/plugin.json")
  assert_eq "$manifest" "$(cat "$SKILL/VERSION")"
}

for test in reviewer_has_every_category reviewer_has_method_markers reviewer_cannot_edit \
  no_framework_is_named skill_stays_short limits_are_stated_once skill_shows_both_tables \
  brief_and_findings_match variant_changes_only_the_method \
  readme_shows_the_tested_lines versions_match; do
  t $test
done
finish
