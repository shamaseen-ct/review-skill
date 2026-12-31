# Shared helpers for the script tests. Source it from a tests/*.test.sh file.
# TEST_SH picks the shell the scripts run in, so they can be tried in several.

REPO_ROOT=$(cd "$(dirname "$0")/.." && pwd)
SKILL="$REPO_ROOT/senior-review"
TEST_SH=${TEST_SH:-sh}
TEST_TMP=$(mktemp -d)
trap 'rm -rf "$TEST_TMP"' EXIT
TEST_NAME=
TEST_N=0
PASSED=0
FAILED=0

# Keep the developer's own git settings out of the tests.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

pass() { PASSED=$((PASSED + 1)); }

fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL %s: %s\n' "$TEST_NAME" "$1"
}

# t <function>: run one test in a fresh folder whose path has a space in it.
t() {
  TEST_NAME=$1
  TEST_N=$((TEST_N + 1))
  WORK="$TEST_TMP/$TEST_N/my project"
  mkdir -p "$WORK"
  cd "$WORK" || exit 1
  "$1"
}

# new_repo [branch]: a git repo in the current folder with one commit.
new_repo() {
  git init -q -b "${1:-main}" .
  echo start > start.txt
  git add start.txt
  git commit -q -m start
}

commit_all() { git add -A && git commit -q -m "$1"; }

# lines <n> [text]: n different lines.
lines() { awk -v n="$1" -v s="${2:-line}" 'BEGIN { for (i = 1; i <= n; i++) print s, i }'; }

# assert_has <text> <line>: one of the lines is exactly this one.
assert_has() {
  if printf '%s\n' "$1" | grep -qxF -- "$2"; then pass; else
    fail "expected the line [$2] in:
$1"
  fi
}

# assert_match <text> <regex>: some line matches.
assert_match() {
  if printf '%s\n' "$1" | grep -qE -- "$2"; then pass; else
    fail "expected a match for [$2] in:
$1"
  fi
}

# assert_not <text> <words>: the words appear nowhere.
assert_not() {
  if printf '%s\n' "$1" | grep -qF -- "$2"; then
    fail "did not expect [$2] in:
$1"
  else pass; fi
}

assert_eq() {
  if [ "$1" = "$2" ]; then pass; else fail "expected [$2], got [$1]"; fi
}

finish() {
  printf '%s: %s passed, %s failed\n' "$(basename "$0")" "$PASSED" "$FAILED"
  [ "$FAILED" -eq 0 ]
}
