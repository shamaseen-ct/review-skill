#!/bin/sh
# Prints one line with the tokens a review's agents used, sub-agents included.
#
#   tokens.sh <session-id> <main-agent-id>...
#
# Adds up every request in the agents' logs. Reads only numbers and IDs from
# them. Prints nothing if the logs are missing or look different than expected.

# Only letters, digits, - and _, so an ID can't reach outside the log folder.
valid_id() {
  case $1 in
    '' | *[!A-Za-z0-9_-]*) return 1 ;;
  esac
}

# The given agents and every agent they started, one ID per line.
with_sub_agents() {
  found=$1
  checked=
  while [ "$found" != "$checked" ]; do
    checked=$found
    for meta in "$logs"/agent-*.meta.json; do
      [ -f "$meta" ] || continue
      id=${meta##*/agent-}
      id=${id%.meta.json}
      parent=$(sed -n 's/.*"parentAgentId" *: *"\([A-Za-z0-9_-]*\)".*/\1/p' "$meta")
      [ -n "$parent" ] || continue
      if printf '%s\n' "$found" | grep -qxF -- "$parent" &&
        ! printf '%s\n' "$found" | grep -qxF -- "$id"; then
        found="$found
$id"
      fi
    done
  done
  printf '%s\n' "$found"
}

# One line per agent log that has usage figures: new, cached, written.
# A request can span several rows with the same message ID; the last one counts.
usage_of() {
  awk '
    function number(text, key, at) {
      at = index(text, "\"" key "\":")
      if (!at) return 0
      return substr(text, at + length(key) + 3) + 0
    }
    /"type" *: *"assistant"/ && /"id":"msg_/ {
      at = index($0, "\"usage\":{")
      if (!at) next
      usage = substr($0, at)
      id = substr($0, index($0, "\"id\":\"msg_") + 6)
      id = substr(id, 1, index(id, "\"") - 1)
      new[id] = number(usage, "input_tokens") + number(usage, "cache_creation_input_tokens")
      cached[id] = number(usage, "cache_read_input_tokens")
      written[id] = number(usage, "output_tokens")
      seen = 1
    }
    END {
      if (!seen) exit
      for (id in new) { n += new[id]; c += cached[id]; w += written[id] }
      printf "%.0f %.0f %.0f\n", n, c, w
    }' "$1"
}

main() {
  [ $# -ge 2 ] || return 0
  valid_id "$1" || return 0
  logs=
  for folder in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$1"/subagents; do
    [ -d "$folder" ] && logs=$folder
  done
  [ -n "$logs" ] || return 0
  shift

  agents=
  for id in "$@"; do
    valid_id "$id" || continue
    printf '%s\n' "$agents" | grep -qxF -- "$id" && continue
    agents="${agents:+$agents
}$id"
  done
  [ -n "$agents" ] || return 0

  with_sub_agents "$agents" | while IFS= read -r id; do
    [ -f "$logs/agent-$id.jsonl" ] && usage_of "$logs/agent-$id.jsonl"
  done | awk '
    function pretty(n, digits, out) {
      if (n > 0 && n < 100) return "under 100"
      digits = sprintf("%.0f", int(n / 100 + 0.5) * 100)
      while (length(digits) > 3) {
        out = "," substr(digits, length(digits) - 2) out
        digits = substr(digits, 1, length(digits) - 3)
      }
      return digits out
    }
    { new += $1; cached += $2; written += $3; count++ }
    END {
      if (!count) exit
      printf "Reviewer tokens: %s new, %s cached, %s written (%d agent%s)\n",
        pretty(new), pretty(cached), pretty(written), count, count == 1 ? "" : "s"
    }'
}

main "$@" 2>/dev/null
exit 0
