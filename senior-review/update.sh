#!/bin/sh
# Updates the senior-review skill in the folder this file is in.
#
#   update.sh                         Get the latest release. Always exits 0, so
#                                     it can't break the command that calls it.
#   update.sh --from <dir> --to <dir> Put one copy in place of another. Used by
#                                     install.sh and by the plain update.
#
# SENIOR_REVIEW_URL replaces the download address.

URL=${SENIOR_REVIEW_URL:-https://github.com/shamaseen-ct/senior-review/releases/latest/download/senior-review.tar.gz}

download() {
  if command -v curl > /dev/null 2>&1; then
    curl -fsSL --connect-timeout 10 --max-time 60 -o "$2" "$1"
  else
    wget -q -T 10 -t 1 -O "$2" "$1"
  fi
}

is_skill() {
  [ -s "$1/VERSION" ] && [ -s "$1/SKILL.md" ] && [ -s "$1/update.sh" ] &&
    [ -s "$1/.claude-plugin/plugin.json" ]
}

# Leaves either the old or the new folder in place, never half of one.
tidy() {
  if [ -d "$OLD" ]; then
    if [ -e "$TO" ]; then rm -rf "$OLD"; else mv "$OLD" "$TO"; fi
  fi
  rm -rf "$NEW"
}

copy_files() {
  for item in "$1"/* "$1"/.[!.]*; do
    [ -e "$item" ] || continue
    # The behaviour tests are for people who work on the skill itself.
    [ "$(basename "$item")" = evals ] && continue
    cp -Rp "$item" "$2/" || return 1
  done
}

replace() {
  TO=$2
  parent=$(dirname "$TO")
  NEW="$parent/.senior-review.new.$$"
  OLD="$parent/.senior-review.old.$$"
  is_skill "$1" || { echo "$1 isn't a copy of senior-review" >&2; return 1; }
  mkdir -p "$parent" || return 1
  trap 'tidy; exit 1' HUP INT TERM
  if mkdir "$NEW" && copy_files "$1" "$NEW" &&
    { [ ! -e "$TO" ] || mv "$TO" "$OLD"; } && mv "$NEW" "$TO"; then
    tidy
    return 0
  fi
  tidy
  return 1
}

update() {
  # A build or a deploy should use the version that's committed.
  [ -z "$CI" ] && [ "$NODE_ENV" != production ] && [ "$COMPOSER_DEV_MODE" != 0 ] &&
    [ "$npm_config_production" != true ] || return 0
  case $npm_config_omit in *dev*) return 0 ;; esac

  here=$(cd "$(dirname "$0")" && pwd -P) || return 0
  current=$(cat "$here/VERSION" 2> /dev/null)
  if [ -d "$here/evals" ]; then
    echo "senior-review: this is the skill's source folder, so it wasn't updated."
    return 0
  fi

  tmp=$(mktemp -d) || return 0
  trap 'rm -rf "$tmp"' EXIT
  trap 'exit 0' HUP INT TERM

  if ! { download "$URL" "$tmp/release.tar.gz" && tar -xzf "$tmp/release.tar.gz" -C "$tmp" &&
    is_skill "$tmp/senior-review"; } > /dev/null 2>&1; then
    echo "senior-review: couldn't get the latest version, keeping $current."
    return 0
  fi

  latest=$(cat "$tmp/senior-review/VERSION")
  [ "$latest" != "$current" ] || return 0

  if sh "$tmp/senior-review/update.sh" --from "$tmp/senior-review" --to "$here" > /dev/null 2>&1; then
    echo "senior-review: updated from $current to $latest. Commit the changed files to share it."
  else
    echo "senior-review: couldn't replace $here, keeping $current."
  fi
}

main() {
  if [ $# -eq 0 ]; then
    update
    exit 0
  fi
  if [ $# -ne 4 ] || [ "$1" != --from ] || [ "$3" != --to ]; then
    echo "Usage: update.sh [--from <dir> --to <dir>]" >&2
    exit 2
  fi
  replace "$2" "$4"
  exit $?
}

# On the last line, so the whole file is read before it replaces itself.
main "$@"
