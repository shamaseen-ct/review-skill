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

# A pull request can be reviewed from another branch, so neither its text nor its
# code is what the current folder has.
skill_reads_the_right_pull_request() {
  text=$(cat "$SKILL/SKILL.md")
  assert_match "$text" 'gh pr view <number> --json title,body'
  assert_match "$text" 'git show <HEAD>:<path>'
}

# The agent's findings and its "finished" notice are two messages.
skill_prints_once() {
  assert_match "$(cat "$SKILL/SKILL.md")" 'notice.*has finished'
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

for test in reviewer_has_every_category reviewer_cannot_edit \
  no_framework_is_named skill_stays_short limits_are_stated_once skill_shows_both_tables \
  brief_and_findings_match skill_reads_the_right_pull_request skill_prints_once \
  readme_shows_the_tested_lines versions_match; do
  t $test
done
finish
