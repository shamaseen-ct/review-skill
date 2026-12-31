#!/bin/sh
# Installs the senior-review skill in the project you're in:
#
#   curl -fsSL https://raw.githubusercontent.com/shamaseen-ct/senior-review/main/install.sh | sh
#
# or, from a clone of this repository: sh <clone>/install.sh
#
# SENIOR_REVIEW_URL replaces the download address.

URL=${SENIOR_REVIEW_URL:-https://github.com/shamaseen-ct/senior-review/releases/latest/download/senior-review.tar.gz}
FOLDER=.claude/skills/senior-review

stop() {
  echo "senior-review: $1" >&2
  exit 1
}

download() {
  if command -v curl > /dev/null 2>&1; then
    curl -fsSL --connect-timeout 10 --max-time 60 -o "$2" "$1"
  else
    wget -q -T 10 -t 1 -O "$2" "$1"
  fi
}

main() {
  source=
  # When this comes from a pipe, $0 is the name of the shell.
  if [ -f "$0" ] && [ -f "$(dirname "$0")/senior-review/update.sh" ]; then
    source="$(dirname "$0")/senior-review"
  else
    tmp=$(mktemp -d) || stop "couldn't create a temporary folder."
    trap 'rm -rf "$tmp"' EXIT
    trap 'exit 1' HUP INT TERM
    download "$URL" "$tmp/release.tar.gz" || stop "couldn't download $URL"
    tar -xzf "$tmp/release.tar.gz" -C "$tmp" 2> /dev/null || stop "couldn't unpack $URL"
    source="$tmp/senior-review"
    [ -f "$source/update.sh" ] || stop "couldn't find the skill in $URL"
  fi

  sh "$source/update.sh" --from "$source" --to "$PWD/$FOLDER" || stop "couldn't write to $FOLDER"

  echo "senior-review $(cat "$FOLDER/VERSION") is installed in $FOLDER."
  echo "Commit that folder, so everyone on the project has it. Then start Claude Code and type /senior-review."
}

# On the last line, so a download that breaks off runs nothing.
main "$@"
