#!/bin/sh
# Builds every sample project of the behaviour tests and checks that it's what
# its case says it is. Costs no tokens: nothing here talks to Claude.
. "$(dirname "$0")/lib.sh"

EVALS="$SKILL/evals"

# sample <case>: build it in the current folder and read its facts.
sample() {
  bash "$EVALS/$1/setup.sh" > ../setup.log 2>&1 || fail "$1: setup failed: $(tail -3 ../setup.log)"
  OUT=$("$TEST_SH" "$SKILL/scripts/change.sh" main)
  ADDED=$(printf '%s\n' "$OUT" | sed -n 's/^ADDED //p')
  FILES=$(printf '%s\n' "$OUT" | sed -n 's/^FILES //p')
}

every_case_is_complete() {
  for folder in "$EVALS"/*/; do
    name=$(basename "$folder")
    [ "$name" = results ] && continue
    if [ -f "$folder/setup.sh" ] && [ -f "$folder/case.yaml" ]; then pass; else fail "$name is incomplete"; fi
    assert_has "$(cat "$folder/case.yaml")" "name: $name"
  done
}

every_sample_works() {
  command -v node > /dev/null || { echo "skipped every_sample_works: no node"; return; }
  for folder in "$EVALS"/*/; do
    name=$(basename "$folder")
    [ -f "$folder/setup.sh" ] || continue
    mkdir "$name" && cd "$name" || return
    sample "$name"
    assert_eq "$(git status --porcelain)" ""
    if node --test > ../node.log 2>&1; then pass; else fail "$name: its own tests fail"; fi
    cd ..
  done
}

round_two_has_grown() {
  sample round-two
  assert_eq "$FILES files, +$ADDED" "4 files, +64"
  notes=$(cat "$(printf '%s\n' "$OUT" | sed -n 's/^NOTES //p')")
  assert_has "$notes" "first-review: 3 files, +37 lines"
  flagged=$(printf '%s\n' "$notes" | grep -o "const HEADER = '[^']*';")
  assert_has "$(cat src/csv.js)" "$flagged"
}

unrelated_kept_matches_its_notes() {
  sample unrelated-kept
  notes=$(cat "$(printf '%s\n' "$OUT" | sed -n 's/^NOTES //p')")
  assert_has "$notes" "first-review: $FILES files, +$ADDED lines"
  assert_eq "$(grep -n 'addNote(order.id' src/notes.js | cut -d: -f1)" 25
  assert_match "$notes" 'src/notes\.js:25 '
}

sizes_fit_the_limits() {
  mkdir a b c
  (cd a && sample large-split && [ "$ADDED" -gt 800 ]) && pass || fail "large-split is too small to split"
  (cd b && sample unrelated-workflow && [ "$ADDED" -gt 237 ]) && pass || fail "the unrelated workflow is under 200 lines"
  (cd c && sample crud && [ "$ADDED" -lt 800 ]) && pass || fail "crud is large enough to split"
}

for test in every_case_is_complete every_sample_works round_two_has_grown \
  unrelated_kept_matches_its_notes sizes_fit_the_limits; do
  t $test
done
finish
