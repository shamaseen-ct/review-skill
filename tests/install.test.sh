#!/bin/sh
. "$(dirname "$0")/lib.sh"
unset CI NODE_ENV npm_config_omit npm_config_production COMPOSER_DEV_MODE

DEST=.claude/skills/senior-review
NOWHERE="file://$TEST_TMP/no-such-file.tar.gz"

# release <version> [extra-file]: a release archive. Prints its address.
release() {
  folder="$TEST_TMP/$TEST_N/release-$1"
  mkdir -p "$folder"
  cp -R "$SKILL" "$folder/senior-review"
  rm -rf "$folder/senior-review/evals"
  echo "$1" > "$folder/senior-review/VERSION"
  [ -z "$2" ] || echo extra > "$folder/senior-review/$2"
  tar -czf "$folder.tar.gz" -C "$folder" senior-review
  echo "file://$folder.tar.gz"
}

# install <address>: the way "curl ... | sh" does it.
install() {
  OUT=$(SENIOR_REVIEW_URL="$1" "$TEST_SH" < "$REPO_ROOT/install.sh" 2>&1)
  CODE=$?
}

update() {
  OUT=$(SENIOR_REVIEW_URL="$1" "$TEST_SH" $DEST/update.sh 2>&1)
  CODE=$?
}

# project: a git project with version 1.0.0 installed and committed.
project() {
  new_repo
  install "$(release 1.0.0 old-file.md)"
  commit_all "Add senior-review"
}

line_count() { printf '%s' "$1" | grep -c ''; }

unchanged() {
  assert_eq "$CODE" 0
  assert_eq "$(cat $DEST/VERSION)" 1.0.0
  assert_eq "$(git status --porcelain)" ""
  assert_eq "$(ls -A .claude/skills)" senior-review
}

fresh_install() {
  install "$(release 1.0.0)"
  assert_eq "$CODE" 0
  for file in SKILL.md VERSION update.sh agents/reviewer.md scripts/change.sh scripts/tokens.sh .claude-plugin/plugin.json; do
    if [ -f "$DEST/$file" ]; then pass; else fail "$file is missing"; fi
  done
  if [ -x "$DEST/scripts/change.sh" ]; then pass; else fail "change.sh can't be run"; fi
  assert_eq "$(ls -A .claude/skills)" senior-review
  assert_match "$OUT" '1\.0\.0'
  assert_match "$OUT" '[Cc]ommit'
}

install_from_clone() {
  mkdir ../clone
  cp -R "$REPO_ROOT/install.sh" "$SKILL" ../clone/
  OUT=$(SENIOR_REVIEW_URL="$NOWHERE" "$TEST_SH" ../clone/install.sh 2>&1)
  assert_eq "$?" 0
  assert_eq "$(cat $DEST/VERSION)" "$(cat "$SKILL/VERSION")"
  if [ -e $DEST/evals ]; then fail "evals were copied"; else pass; fi
}

install_failure() {
  install "$NOWHERE"
  assert_eq "$CODE" 1
  assert_match "$OUT" "[Cc]ouldn't"
  if [ -e .claude ]; then fail "left something behind"; else pass; fi
}

built_release_installs() {
  "$TEST_SH" "$REPO_ROOT/scripts/build-release.sh" ../out > /dev/null
  assert_eq "$(tar -tzf ../out/senior-review.tar.gz | grep -c evals)" 0
  install "file://$TEST_TMP/$TEST_N/out/senior-review.tar.gz"
  assert_eq "$CODE" 0
  assert_eq "$(cat $DEST/VERSION)" "$(cat "$SKILL/VERSION")"
}

update_to_newer() {
  project
  update "$(release 1.1.0 new-file.md)"
  assert_eq "$CODE" 0
  assert_eq "$(cat $DEST/VERSION)" 1.1.0
  assert_match "$OUT" '1\.0\.0.*1\.1\.0'
  assert_match "$OUT" '[Cc]ommit'
  if [ -f $DEST/new-file.md ]; then pass; else fail "a new file is missing"; fi
}

removes_old_files() {
  project
  update "$(release 1.1.0)"
  if [ -e $DEST/old-file.md ]; then fail "a dropped file is still there"; else pass; fi
}

same_version() {
  project
  update "$(release 1.0.0)"
  unchanged
}

offline() {
  project
  update "$NOWHERE"
  unchanged
  assert_eq "$(line_count "$OUT")" 1
}

not_our_archive() {
  project
  echo '<html>Log in to the Wi-Fi</html>' > ../page.html
  update "file://$TEST_TMP/$TEST_N/page.html"
  unchanged
  assert_eq "$(line_count "$OUT")" 1
}

some_other_archive() {
  project
  mkdir ../other && echo hi > ../other/readme
  tar -czf ../other.tar.gz -C .. other
  update "file://$TEST_TMP/$TEST_N/other.tar.gz"
  unchanged
  assert_eq "$(line_count "$OUT")" 1
}

truncated_archive() {
  project
  whole=$(release 1.1.0)
  whole=${whole#file://}
  size=$(wc -c < "$whole")
  head -c $((size / 2)) "$whole" > ../half.tar.gz
  update "file://$TEST_TMP/$TEST_N/half.tar.gz"
  unchanged
  assert_eq "$(line_count "$OUT")" 1
}

ci() {
  project
  newer=$(release 1.1.0)
  OUT=$(CI=true SENIOR_REVIEW_URL="$newer" "$TEST_SH" $DEST/update.sh 2>&1)
  CODE=$?
  unchanged
  assert_eq "$OUT" ""
}

# A deploy should use the version that's committed too.
production_install() {
  project
  newer=$(release 1.1.0)
  for setting in NODE_ENV=production npm_config_omit=dev npm_config_production=true COMPOSER_DEV_MODE=0; do
    OUT=$(env "$setting" SENIOR_REVIEW_URL="$newer" "$TEST_SH" $DEST/update.sh 2>&1)
    CODE=$?
    unchanged
    assert_eq "$OUT" ""
  done
}

nothing_else_touched() {
  project
  mkdir -p .claude/skills/other
  echo mine > .claude/skills/other/SKILL.md
  echo '- Skip the Performance category.' > .claude/senior-review.md
  echo '{}' > .claude/settings.json
  commit_all "Our own files"
  update "$(release 1.1.0)"
  assert_eq "$(git status --porcelain | grep -v " $DEST/")" ""
  assert_eq "$(cat .claude/senior-review.md)" '- Skip the Performance category.'
}

works_from_another_folder() {
  project
  newer=$(release 1.1.0)
  here=$PWD
  cd /
  SENIOR_REVIEW_URL="$newer" "$TEST_SH" "$here/$DEST/update.sh" > /dev/null 2>&1
  cd "$here" || return
  assert_eq "$(cat $DEST/VERSION)" 1.1.0
}

folder_cannot_be_replaced() {
  [ "$(id -u)" -ne 0 ] || { echo "skipped folder_cannot_be_replaced: running as root"; return; }
  project
  newer=$(release 1.1.0)
  chmod a-w .claude/skills
  update "$newer"
  chmod u+w .claude/skills
  unchanged
  assert_eq "$(line_count "$OUT")" 1
}

# Running it in a clone of this repository would delete the behaviour tests.
source_folder_is_left_alone() {
  project
  newer=$(release 1.1.0)
  mkdir $DEST/evals && echo mine > $DEST/evals/case
  update "$newer"
  assert_eq "$CODE" 0
  assert_eq "$(cat $DEST/VERSION)" 1.0.0
  assert_eq "$(cat $DEST/evals/case)" mine
}

composer_scripts() {
  cat > composer.json <<'EOF'
{
  "repositories": { "packagist.org": false },
  "scripts": {
    "review:update": "sh .claude/skills/senior-review/update.sh",
    "post-update-cmd": ["@review:update"]
  }
}
EOF
  commit_all "Update the skill with Composer"
  export COMPOSER_HOME="$TEST_TMP/composer" COMPOSER_ALLOW_SUPERUSER=1
}

composer_update() {
  command -v composer > /dev/null || { echo "skipped composer_update: no composer"; return; }
  project
  composer_scripts
  SENIOR_REVIEW_URL="$NOWHERE" composer update --no-interaction > ../composer.log 2>&1
  assert_eq "$?" 0
  assert_eq "$(cat $DEST/VERSION)" 1.0.0
  SENIOR_REVIEW_URL="$(release 1.1.0)" composer update --no-interaction > ../composer.log 2>&1
  assert_eq "$?" 0
  assert_eq "$(cat $DEST/VERSION)" 1.1.0
}

composer_install_no_dev() {
  command -v composer > /dev/null || { echo "skipped composer_install_no_dev: no composer"; return; }
  project
  composer_scripts
  SENIOR_REVIEW_URL="$NOWHERE" composer update --no-interaction > ../composer.log 2>&1
  SENIOR_REVIEW_URL="$(release 1.1.0)" composer install --no-dev --no-interaction > ../composer.log 2>&1
  assert_eq "$?" 0
  assert_eq "$(cat $DEST/VERSION)" 1.0.0
}

npm_scripts() {
  cat > package.json <<'EOF'
{
  "name": "app",
  "version": "1.0.0",
  "scripts": {
    "review:update": "sh .claude/skills/senior-review/update.sh",
    "postinstall": "[ ! -f .claude/skills/senior-review/update.sh ] || sh .claude/skills/senior-review/update.sh"
  }
}
EOF
  export npm_config_cache="$TEST_TMP/npm" npm_config_update_notifier=false npm_config_audit=false
}

npm_update() {
  command -v npm > /dev/null || { echo "skipped npm_update: no npm"; return; }
  project
  npm_scripts
  SENIOR_REVIEW_URL="$(release 1.1.0)" npm run review:update > ../npm.log 2>&1
  assert_eq "$?" 0
  assert_eq "$(cat $DEST/VERSION)" 1.1.0
}

npm_postinstall() {
  command -v npm > /dev/null || { echo "skipped npm_postinstall: no npm"; return; }
  project
  npm_scripts
  newer=$(release 1.1.0)
  SENIOR_REVIEW_URL="$newer" npm install --omit=dev > ../npm.log 2>&1
  assert_eq "$(cat $DEST/VERSION)" 1.0.0
  SENIOR_REVIEW_URL="$newer" npm install > ../npm.log 2>&1
  assert_eq "$(cat $DEST/VERSION)" 1.1.0
}

npm_postinstall_without_folder() {
  command -v npm > /dev/null || { echo "skipped npm_postinstall_without_folder: no npm"; return; }
  npm_scripts
  npm install --omit=dev > ../npm.log 2>&1
  assert_eq "$?" 0
}

for test in fresh_install install_from_clone install_failure built_release_installs update_to_newer \
  removes_old_files same_version offline not_our_archive some_other_archive truncated_archive ci production_install \
  nothing_else_touched works_from_another_folder folder_cannot_be_replaced \
  source_folder_is_left_alone composer_update composer_install_no_dev \
  npm_update npm_postinstall npm_postinstall_without_folder; do
  t $test
done
finish
