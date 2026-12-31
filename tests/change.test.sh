#!/bin/sh
. "$(dirname "$0")/lib.sh"

# A gh that finds no pull request, so the tests never reach the network.
STUB="$TEST_TMP/stub"
mkdir -p "$STUB"
printf '#!/bin/sh\nexit 1\n' > "$STUB/gh"
chmod +x "$STUB/gh"
PATH="$STUB:$PATH"
export PATH

change() {
  OUT=$("$TEST_SH" "$SKILL/scripts/change.sh" "$@" 2>&1)
  CODE=$?
}

tab=$(printf '\t')

branch_diff() {
  new_repo
  git switch -q -c feature
  lines 10 > ten.txt
  commit_all "Add ten lines"
  change
  assert_eq "$CODE" 0
  assert_has "$OUT" "BRANCH feature"
  assert_has "$OUT" "BASE main"
  assert_has "$OUT" "HEAD worktree"
  assert_has "$OUT" "FILES 1"
  assert_has "$OUT" "ADDED 10"
  assert_has "$OUT" "REMOVED 0"
  assert_has "$OUT" "Add ten lines"
  assert_has "$OUT" "10${tab}0${tab}A${tab}ten.txt"
  assert_has "$OUT" "DIFF git diff -M $(git rev-parse --short main)"
  assert_has "$OUT" "ROOT $(git rev-parse --show-toplevel)"
}

includes_uncommitted_and_new() {
  new_repo
  git switch -q -c feature
  echo more >> start.txt
  lines 3 > "new file.txt"
  change
  assert_has "$OUT" "FILES 2"
  assert_has "$OUT" "ADDED 4"
  assert_has "$OUT" "1${tab}0${tab}M${tab}start.txt"
  assert_has "$OUT" "3${tab}0${tab}NEW${tab}new file.txt"
}

ignores_placeholders() {
  new_repo
  git switch -q -c feature
  echo more >> start.txt
  : > .bashrc
  change
  assert_has "$OUT" "FILES 1"
  assert_not "$OUT" ".bashrc"
}

skips_generated() {
  new_repo
  git switch -q -c feature
  lines 500 > package-lock.json
  lines 5 > five.txt
  mkdir -p vendor/lib .claude/skills/senior-review src
  lines 50 > vendor/lib/a.txt
  lines 50 > .claude/skills/senior-review/SKILL.md
  lines 50 > src/schema.txt
  echo 'src/schema.txt linguist-generated=true' > .gitattributes
  commit_all "Add files"
  change
  assert_has "$OUT" "FILES 2"
  assert_has "$OUT" "ADDED 6"
  assert_has "$OUT" "0${tab}0${tab}SKIP${tab}package-lock.json"
  assert_has "$OUT" "0${tab}0${tab}SKIP${tab}vendor/lib/a.txt"
  assert_has "$OUT" "0${tab}0${tab}SKIP${tab}src/schema.txt"
  assert_has "$OUT" "0${tab}0${tab}SKIP${tab}.claude/skills/senior-review/SKILL.md"
}

ignore_argument() {
  new_repo
  git switch -q -c feature
  mkdir -p src/legacy src/legacy2
  lines 7 > src/legacy/old.txt
  lines 2 > src/legacy2/kept.txt
  change --ignore src/legacy/ --ignore ./start.txt
  assert_has "$OUT" "FILES 1"
  assert_has "$OUT" "ADDED 2"
  assert_has "$OUT" "0${tab}0${tab}SKIP${tab}src/legacy/old.txt"
  assert_has "$OUT" "2${tab}0${tab}NEW${tab}src/legacy2/kept.txt"
}

rename() {
  new_repo
  lines 300 > old.txt
  commit_all "Add old"
  git switch -q -c feature
  git mv old.txt new.txt
  lines 300 | sed '150s/.*/changed/' > new.txt
  commit_all "Rename"
  change
  assert_has "$OUT" "FILES 1"
  assert_has "$OUT" "ADDED 1"
  assert_has "$OUT" "1${tab}1${tab}R${tab}old.txt -> new.txt"
}

# The same file, moved without telling git, isn't 300 new lines.
rename_not_staged() {
  new_repo
  lines 300 > "old name.txt"
  lines 40 other > gone.txt
  commit_all "Add old"
  git switch -q -c feature
  lines 300 | sed '150s/.*/changed/' > "new name.txt"
  rm "old name.txt" gone.txt
  lines 5 fresh > fresh.txt
  before=$(git status --porcelain; cksum .git/index; find .git/objects -type f | sort)
  change
  assert_has "$OUT" "FILES 3"
  assert_has "$OUT" "ADDED 6"
  assert_has "$OUT" "1${tab}1${tab}NEW${tab}old name.txt -> new name.txt"
  assert_has "$OUT" "5${tab}0${tab}NEW${tab}fresh.txt"
  assert_has "$OUT" "0${tab}40${tab}D${tab}gone.txt"
  assert_eq "$(git status --porcelain; cksum .git/index; find .git/objects -type f | sort)" "$before"
}

rename_not_staged_read_only() {
  new_repo
  lines 30 > old.txt
  commit_all "Add old"
  git switch -q -c feature
  mv old.txt new.txt
  OUT=$(TMPDIR=/no/such/folder "$TEST_SH" "$SKILL/scripts/change.sh" 2>&1)
  assert_has "$OUT" "30${tab}0${tab}NEW${tab}new.txt"
  assert_has "$OUT" "0${tab}30${tab}D${tab}old.txt"
}

# A folder called vendor or dist is only generated where a package manager or a
# build puts it. Anywhere else it's somebody's code.
keeps_handwritten_folders() {
  new_repo
  git switch -q -c feature
  mkdir -p app/vendor src/dist packages/ui/dist tools/vendor dist public/vendor/x lib/node_modules/y
  echo '{}' > packages/ui/package.json
  echo 'module x' > tools/go.mod
  lines 2 > app/vendor/orders.txt
  lines 3 > src/dist/plan.txt
  for file in packages/ui/dist/a.txt tools/vendor/b.txt dist/c.txt public/vendor/x/d.txt lib/node_modules/y/e.txt; do
    lines 50 > $file
  done
  commit_all "Add folders"
  change
  assert_has "$OUT" "FILES 4"
  assert_has "$OUT" "ADDED 7"
  assert_has "$OUT" "2${tab}0${tab}A${tab}app/vendor/orders.txt"
  assert_has "$OUT" "3${tab}0${tab}A${tab}src/dist/plan.txt"
  assert_eq "$(printf '%s\n' "$OUT" | grep -c "${tab}SKIP${tab}")" 5
}

# Your own copy of the base is often behind. The change merges into the remote one.
base_argument_prefers_remote() {
  new_repo develop
  git clone -q . "$TEST_TMP/$TEST_N/clone"
  lines 50 > merged.txt
  commit_all "Merged by somebody else"
  cd "$TEST_TMP/$TEST_N/clone" || return
  git fetch -q
  git switch -q -c feature origin/develop
  echo more >> start.txt
  commit_all "Mine"
  change develop
  assert_has "$OUT" "BASE origin/develop"
  assert_has "$OUT" "ADDED 1"
  change HEAD~1
  assert_has "$OUT" "BASE HEAD~1"
  change HEAD
  assert_eq "$OUT" EMPTY
  change origin/develop
  assert_has "$OUT" "BASE origin/develop"
}

binary_and_deleted() {
  new_repo
  lines 4 > gone.txt
  commit_all "Add gone"
  git switch -q -c feature
  printf 'a\000b\000' > image.bin
  git rm -q gone.txt
  commit_all "Swap"
  printf 'c\000d\000' > other.bin
  change
  assert_eq "$CODE" 0
  assert_has "$OUT" "FILES 3"
  assert_has "$OUT" "REMOVED 4"
  assert_has "$OUT" "0${tab}0${tab}A${tab}image.bin"
  assert_has "$OUT" "0${tab}0${tab}NEW${tab}other.bin"
  assert_has "$OUT" "0${tab}4${tab}D${tab}gone.txt"
}

default_branch_master() {
  new_repo master
  git switch -q -c feature
  echo more >> start.txt
  change
  assert_has "$OUT" "BASE master"
}

remote_default_branch() {
  new_repo develop
  git clone -q . "$TEST_TMP/$TEST_N/clone"
  cd "$TEST_TMP/$TEST_N/clone" || return
  git switch -q -c feature
  echo more >> start.txt
  change
  assert_has "$OUT" "BASE origin/develop"
}

pull_request_target() {
  new_repo
  git branch release
  git clone -q . "$TEST_TMP/$TEST_N/clone"
  cd "$TEST_TMP/$TEST_N/clone" || return
  git switch -q -c feature
  echo more >> start.txt
  mkdir ../bin
  printf '#!/bin/sh\necho release\n' > ../bin/gh
  chmod +x ../bin/gh
  OUT=$(PATH="$(cd ../bin && pwd):$PATH" "$TEST_SH" "$SKILL/scripts/change.sh" 2>&1)
  assert_has "$OUT" "BASE origin/release"
}

pull_request_number() {
  new_repo
  git switch -q -c theirs
  lines 6 > six.txt
  commit_all "Their change"
  git update-ref refs/pull/7/head theirs
  sha=$(git rev-parse theirs)
  git switch -q main
  git branch -q -D theirs
  git clone -q . "$TEST_TMP/$TEST_N/clone"
  cd "$TEST_TMP/$TEST_N/clone" || return
  mkdir ../bin
  printf '#!/bin/sh\necho "main %s"\n' "$sha" > ../bin/gh
  chmod +x ../bin/gh
  OUT=$(PATH="$(cd ../bin && pwd):$PATH" "$TEST_SH" "$SKILL/scripts/change.sh" 7 2>&1)
  short=$(git rev-parse --short "$sha")
  assert_has "$OUT" "HEAD $short"
  assert_has "$OUT" "DIFF git diff -M $(git rev-parse --short origin/main) $short"
  assert_has "$OUT" "6${tab}0${tab}A${tab}six.txt"
  assert_match "$OUT" '^NOTES \.senior-review/pr-7-[0-9a-f]{8}\.md$'
  assert_eq "$(git symbolic-ref --short HEAD)" main
  assert_eq "$(git status --porcelain)" ""
}

pr_without_gh() {
  new_repo
  mkdir ../tools
  for tool in git awk sed grep tr cut paste mktemp rm mkdir cat wc dirname head; do
    ln -s "$(command -v $tool)" "../tools/$tool"
  done
  shell=$(command -v "$TEST_SH")
  OUT=$(PATH="$(cd ../tools && pwd)" "$shell" "$SKILL/scripts/change.sh" 12 2>&1)
  CODE=$?
  assert_eq "$CODE" 1
  assert_match "$OUT" '^ERROR .*gh'
}

no_base_found() {
  new_repo trunk-x
  echo more >> start.txt
  change
  assert_eq "$CODE" 1
  assert_match "$OUT" '^ERROR .*base branch'
}

no_shared_history() {
  new_repo
  git switch -q --orphan feature
  lines 3 > a.txt
  commit_all "Unrelated"
  change
  assert_eq "$CODE" 1
  assert_match "$OUT" '^ERROR .*history'
  assert_eq "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" 1
}

merge_conflict() {
  new_repo
  git switch -q -c feature
  echo mine > start.txt
  commit_all mine
  git switch -q main
  echo other > start.txt
  commit_all other
  git switch -q feature
  git merge -q main > /dev/null 2>&1
  change
  assert_eq "$CODE" 1
  assert_match "$OUT" '^ERROR .*conflict'
}

outside_git() {
  OUT=$(GIT_CEILING_DIRECTORIES="$TEST_TMP" "$TEST_SH" "$SKILL/scripts/change.sh" 2>&1)
  CODE=$?
  assert_eq "$CODE" 1
  assert_match "$OUT" '^ERROR .*git'
}

base_argument() {
  new_repo
  git branch release
  git switch -q -c feature
  echo more >> start.txt
  change release
  assert_has "$OUT" "BASE release"
  change no-such-branch
  assert_eq "$CODE" 1
  assert_match "$OUT" '^ERROR .*no-such-branch'
}

notes_name_unique() {
  new_repo
  git switch -q -c a/b-c
  echo more >> start.txt
  change
  first=$(printf '%s\n' "$OUT" | grep '^NOTES ')
  git switch -q -c a-b/c
  change
  second=$(printf '%s\n' "$OUT" | grep '^NOTES ')
  assert_match "$first" '^NOTES \.senior-review/a-b-c-[0-9a-f]{8}\.md$'
  assert_match "$second" '^NOTES \.senior-review/a-b-c-[0-9a-f]{8}\.md$'
  if [ "$first" != "$second" ]; then pass; else fail "both branches use $first"; fi
}

notes_none_on_default() {
  new_repo
  echo more >> start.txt
  change
  assert_has "$OUT" "NOTES none"
  assert_has "$OUT" "1${tab}0${tab}M${tab}start.txt"
}

notes_none_when_detached() {
  new_repo
  git switch -q --detach
  echo more >> start.txt
  change
  assert_has "$OUT" "BRANCH detached"
  assert_has "$OUT" "NOTES none"
}

init_notes_ignored() {
  new_repo
  git switch -q -c feature
  change --init-notes
  assert_match "$OUT" '^NOTES \.senior-review/feature-[0-9a-f]{8}\.md$'
  echo hello > "${OUT#NOTES }"
  assert_eq "$(git status --porcelain)" ""
}

# Round 2 has to find the notes of round 1, wherever Claude is.
init_notes_from_a_subfolder() {
  new_repo
  git switch -q -c feature
  mkdir -p src/deep
  cd src/deep || return
  change --init-notes
  cd ../..
  if [ -f .senior-review/.gitignore ]; then pass; else fail "the notes folder isn't in the root"; fi
  if [ -e src/deep/.senior-review ]; then fail "there's a notes folder in the subfolder"; else pass; fi
}

nothing_changed() {
  new_repo
  git switch -q -c feature
  change
  assert_eq "$CODE" 0
  assert_eq "$OUT" "EMPTY"
}

# A sandbox can give Claude a shell that can't write anywhere.
read_only_shell() {
  [ "$(id -u)" -ne 0 ] || { echo "skipped read_only_shell: running as root"; return; }
  new_repo
  git switch -q -c feature
  lines 5 > "new file.txt"
  lines 3 > yarn.lock
  chmod -R a-w .
  OUT=$(TMPDIR=/no/such/folder "$TEST_SH" "$SKILL/scripts/change.sh" main 2>&1)
  CODE=$?
  NOTES=$(TMPDIR=/no/such/folder "$TEST_SH" "$SKILL/scripts/change.sh" --init-notes 2>&1)
  NOTES_CODE=$?
  chmod -R u+w .
  assert_eq "$CODE" 0
  assert_has "$OUT" "ADDED 5"
  assert_has "$OUT" "$(printf '5\t0\tNEW\tnew file.txt')"
  assert_has "$OUT" "$(printf '0\t0\tSKIP\tyarn.lock')"
  assert_eq "$NOTES_CODE" 1
  assert_eq "$NOTES" "ERROR Couldn't write to .senior-review."
}

for test in branch_diff includes_uncommitted_and_new ignores_placeholders skips_generated \
  ignore_argument rename rename_not_staged rename_not_staged_read_only \
  keeps_handwritten_folders base_argument_prefers_remote init_notes_from_a_subfolder binary_and_deleted default_branch_master remote_default_branch \
  pull_request_target pull_request_number pr_without_gh no_base_found no_shared_history \
  merge_conflict outside_git base_argument notes_name_unique notes_none_on_default \
  notes_none_when_detached init_notes_ignored nothing_changed read_only_shell; do
  t $test
done
finish
