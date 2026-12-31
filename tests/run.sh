#!/bin/sh
# Runs every script test. TEST_SH=bash tests/run.sh tries the scripts in another shell.
cd "$(dirname "$0")/.." || exit 1
status=0
for file in tests/*.test.sh; do
  sh "$file" || status=1
done
exit $status
