#!/bin/sh
# Prints the facts about a change, so the review doesn't have to work them out.
#
#   change.sh [--ignore <path>]... [<base-branch> | <pull-request-number>]
#   change.sh --init-notes
#
# Never switches branches and never edits project files. It doesn't need to write
# anything without --init-notes, so it also works with a read-only shell.

NOTES_DIR=.senior-review
tab=$(printf '\t')

die() {
  printf 'ERROR %s\n' "$1"
  exit 1
}

quiet_git() { git -c core.quotePath=false "$@" 2>/dev/null; }

commit_exists() { quiet_git rev-parse --verify -q "$1^{commit}" >/dev/null; }

# The repo's default branch, without "origin/".
default_branch() {
  name=$(quiet_git symbolic-ref --short refs/remotes/origin/HEAD)
  if [ -n "$name" ]; then
    printf '%s\n' "${name#origin/}"
  elif commit_exists refs/heads/main; then
    echo main
  elif commit_exists refs/heads/master; then
    echo master
  fi
}

# Prefer the remote copy of a branch: it's what the change will merge into.
# Anything that isn't a branch name, such as HEAD~3, is used as it is.
remote_or_local() {
  if [ "$1" != HEAD ] && quiet_git show-ref --verify -q "refs/remotes/origin/$1"; then
    printf 'origin/%s\n' "$1"
  elif commit_exists "$1"; then
    printf '%s\n' "$1"
  fi
}

# Branch names can hold characters that file names can't, so replace those and
# add a short hash of the real name to keep two branches from sharing a file.
notes_path() {
  safe=$(printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '-')
  hash=$(printf '%s' "$1" | git hash-object --stdin | cut -c1-8)
  printf '%s/%s-%s.md\n' "$NOTES_DIR" "$safe" "$hash"
}

branch_notes() {
  if [ "$branch" = detached ] || [ "$branch" = "$default" ]; then
    echo none
  else
    notes_path "$branch"
  fi
}

# tracked_changes [new files]: status and size of every tracked file that
# changed. Both git commands list the files in the same order, so their lines can
# be joined. The new files are the ones that only a temporary index knows.
tracked_changes() {
  {
    printf '%s\n' "$1"
    echo --
    # shellcheck disable=SC2086
    quiet_git diff -M --numstat $range
    echo --
    # shellcheck disable=SC2086
    quiet_git diff -M --name-status $range
  } | awk -F '\t' -v OFS='\t' '
    $0 == "--" { part++; next }
    !part { untracked[$0] = 1; next }
    part == 1 { sizes[++files] = $1 FS $2; next }
    {
      split(sizes[++file], size, FS)
      added = size[1] == "-" ? 0 : size[1]
      removed = size[2] == "-" ? 0 : size[2]
      renamed = $1 ~ /^[RC]/
      path = renamed ? $3 : $2
      status = path in untracked ? "NEW" : substr($1, 1, 1)
      print added, removed, status, path, renamed ? $2 " -> " $3 : path
    }'
}

# New files git doesn't track yet. Empty files and special files are left out:
# tools such as sandboxes leave them behind as placeholders.
untracked_files() {
  quiet_git ls-files --others --exclude-standard | while IFS= read -r file; do
    if [ -f "$file" ] && [ -s "$file" ]; then printf '%s\n' "$file"; fi
  done
}

# untracked_changes <files>
untracked_changes() {
  printf '%s\n' "$1" | while IFS= read -r file; do
    added=$(git diff --no-index --numstat -- /dev/null "$file" 2>/dev/null | cut -f1)
    [ "$added" = - ] && added=0
    printf '%s\t0\tNEW\t%s\t%s\n' "${added:-0}" "$file" "$file"
  done
}

# A file that was moved without telling git looks like one deleted file and one
# new file. Git can match them in a copy of its index that has the new files too.
# Fails if there's nowhere to put the copy.
changes_with_moves() {
  tmp=$(mktemp -d 2>/dev/null) || return 1
  trap 'rm -rf "$tmp"' EXIT
  empty=$(git hash-object --stdin </dev/null)
  cp "$(git rev-parse --git-path index)" "$tmp/index" 2>/dev/null &&
    printf '%s\n' "$1" | sed "s/^/100644 $empty$tab/" |
    GIT_INDEX_FILE="$tmp/index" quiet_git update-index --index-info || return 1
  GIT_INDEX_FILE="$tmp/index"
  export GIT_INDEX_FILE
  tracked_changes "$1"
}

# Runs in a subshell, so nothing it sets or cleans up reaches the rest.
all_changes() {
  untracked=
  [ -n "$head" ] || untracked=$(untracked_files)
  if [ -z "$untracked" ]; then
    tracked_changes
    return
  fi
  # shellcheck disable=SC2086
  if [ -n "$(quiet_git diff --name-only --diff-filter=D $range)" ]; then
    moved=$(changes_with_moves "$untracked") && printf '%s\n' "$moved" && return
  fi
  tracked_changes
  untracked_changes "$untracked"
}

# mark_skipped <changes>: marks files nobody reviews line by line, and drops the
# plain path column.
mark_skipped() {
  {
    printf '%s\n' "$1" | cut -f4 | quiet_git check-attr --stdin linguist-generated |
      sed -n -e 's/: linguist-generated: set$//p' -e 's/: linguist-generated: true$//p'
    echo --
    printf '%s\n' "$1"
  } | IGNORED=$ignored awk -F '\t' -v OFS='\t' '
    BEGIN { count = split(ENVIRON["IGNORED"], ignored, "\n") }
    # A vendor or dist folder is only generated where a tool puts it: at the
    # top, or next to the file that sets up the package. Elsewhere it can be code.
    function has_file(path, line, found) {
      found = (getline line < path) >= 0
      close(path)
      return found
    }
    function generated_folder(path, at, from, parent) {
      if (path ~ /^(public\/)?(vendor|dist|build)\//) return 1
      while (match(substr(path, from + 1), /\/(vendor|dist)\//)) {
        at = from + RSTART
        parent = substr(path, 1, at)
        if (has_file(parent "package.json") || has_file(parent "composer.json") || has_file(parent "go.mod")) return 1
        from = at
      }
      return 0
    }
    function skipped(path, i, name) {
      if (path in skip) return 1
      for (i = 1; i <= count; i++) {
        if (ignored[i] != "" && (path == ignored[i] || index(path, ignored[i] "/") == 1)) return 1
      }
      if (generated_folder(path) || path ~ /(^|\/)node_modules\//) return 1
      if (path ~ /(^|\/)\.claude\/skills\/senior-review\//) return 1
      name = path
      sub(/.*\//, "", name)
      if (name ~ /\.lock$/ || name ~ /\.min\.[^.]+$/ || name ~ /\.map$/) return 1
      return name ~ /^(package-lock\.json|npm-shrinkwrap\.json|pnpm-lock\.yaml|go\.sum|bun\.lockb)$/
    }
    $0 == "--" { listing = 1; next }
    !listing { skip[$0] = 1; next }
    {
      if (skipped($4)) print 0, 0, "SKIP", $5
      else print $1, $2, $3, $5
    }'
}

main() {
  init_notes=
  ignored=
  target=
  while [ $# -gt 0 ]; do
    case $1 in
      --init-notes) init_notes=1 ;;
      --ignore)
        [ $# -ge 2 ] || die "--ignore needs a path."
        path=${2#./}
        ignored="$ignored${path%/}
"
        shift
        ;;
      -*) die "Unknown option $1." ;;
      *) target=$1 ;;
    esac
    shift
  done

  root=$(quiet_git rev-parse --show-toplevel)
  [ -n "$root" ] || die "This folder isn't in a git repository."
  commit_exists HEAD || die "This git repository has no commits yet."

  branch=$(quiet_git symbolic-ref --short -q HEAD) || branch=detached
  default=$(default_branch)

  # Paths from git are relative to the root, and the notes belong there too.
  cd "$root" || die "Couldn't open $root."

  if [ -n "$init_notes" ]; then
    { mkdir -p "$NOTES_DIR" && echo '*' > "$NOTES_DIR/.gitignore"; } 2>/dev/null ||
      die "Couldn't write to $NOTES_DIR."
    printf 'NOTES %s\n' "$(branch_notes)"
    return
  fi

  [ -z "$(quiet_git ls-files --unmerged)" ] ||
    die "This branch has a merge conflict. Resolve it, then review again."

  export GH_PROMPT_DISABLED=1
  head=
  notes=$(branch_notes)
  case $target in
    '')
      base=
      if [ "$branch" != detached ] && [ "$branch" != "$default" ]; then
        pr_base=$(gh pr view --json baseRefName --jq .baseRefName 2>/dev/null </dev/null)
        [ -z "$pr_base" ] || base=$(remote_or_local "$pr_base")
      fi
      [ -n "$base" ] || [ -z "$default" ] || base=$(remote_or_local "$default")
      [ -n "$base" ] ||
        die "Couldn't tell which branch this merges into. Name the base branch, for example: /senior-review develop"
      ;;
    *[!0-9]*)
      base=$(remote_or_local "$target")
      [ -n "$base" ] || die "There is no branch called $target."
      ;;
    *)
      command -v gh >/dev/null 2>&1 ||
        die "Reviewing a pull request by number needs the GitHub CLI, gh. Install it, or check out the branch and review that."
      pr=$(gh pr view "$target" --json baseRefName,headRefOid \
        --jq '.baseRefName + " " + .headRefOid' 2>/dev/null </dev/null)
      [ -n "$pr" ] || die "Couldn't read pull request $target with gh."
      pr_base=${pr% *}
      pr_head=${pr#* }
      quiet_git fetch -q origin "$pr_base" "pull/$target/head" ||
        die "Couldn't fetch pull request $target from origin."
      base=$(remote_or_local "$pr_base")
      [ -n "$base" ] || die "There is no branch called $pr_base."
      if [ "$(quiet_git rev-parse HEAD)" != "$pr_head" ]; then
        head=$(quiet_git rev-parse --short "$pr_head")
        branch="pull request $target"
        notes=$(notes_path "pr-$target")
      fi
      ;;
  esac

  merge_base=$(quiet_git merge-base "$base" "${head:-HEAD}")
  [ -n "$merge_base" ] ||
    die "$base and this branch share no history here. In a shallow clone, run: git fetch --unshallow"
  merge_base=$(quiet_git rev-parse --short "$merge_base")
  range="$merge_base${head:+ $head}"

  all=$(all_changes)
  if [ -z "$all" ]; then
    echo EMPTY
    return
  fi
  changes=$(mark_skipped "$all")

  printf 'BRANCH %s\n' "$branch"
  printf 'BASE %s\n' "$base"
  printf 'MERGE_BASE %s\n' "$merge_base"
  printf 'HEAD %s\n' "${head:-worktree}"
  printf 'ROOT %s\n' "$root"
  printf 'NOTES %s\n' "$notes"
  printf 'DIFF git diff -M %s\n' "$range"
  printf '%s\n' "$changes" | awk -F '\t' '$3 != "SKIP" { files++; added += $1; removed += $2 }
    END { printf "FILES %d\nADDED %d\nREMOVED %d\n", files, added, removed }'
  echo COMMITS
  quiet_git log --format=%s -n 50 "$merge_base..${head:-HEAD}"
  echo CHANGES
  printf '%s\n' "$changes"
}

main "$@"
