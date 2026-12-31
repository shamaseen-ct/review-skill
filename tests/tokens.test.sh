#!/bin/sh
. "$(dirname "$0")/lib.sh"

SESSION=11111111-2222-3333-4444-555555555555

# setup: an empty session log folder in a config folder of its own.
setup() {
  CLAUDE_CONFIG_DIR="$WORK/config"
  export CLAUDE_CONFIG_DIR
  LOGS="$CLAUDE_CONFIG_DIR/projects/-some-project/$SESSION/subagents"
  mkdir -p "$LOGS"
}

# agent <id> [parent-id]
agent() {
  if [ -n "$2" ]; then
    printf '{"agentType":"senior-review:reviewer","parentAgentId":"%s","spawnDepth":2}' "$2" > "$LOGS/agent-$1.meta.json"
  else
    printf '{"agentType":"senior-review:reviewer","spawnDepth":1}' > "$LOGS/agent-$1.meta.json"
  fi
  : > "$LOGS/agent-$1.jsonl"
}

# request <agent-id> <message-id> <input> <cache-write> <cache-read> <output>
request() {
  printf '{"type":"assistant","message":{"id":"msg_%s","type":"message","content":[{"type":"text","text":"a \\"usage\\":{\\"input_tokens\\":999999"}],"usage":{"input_tokens":%s,"cache_creation_input_tokens":%s,"cache_read_input_tokens":%s,"cache_creation":{"ephemeral_5m_input_tokens":777},"output_tokens":%s,"iterations":[{"input_tokens":888,"output_tokens":888}]}}}\n' \
    "$2" "$3" "$4" "$5" "$6" >> "$LOGS/agent-$1.jsonl"
}

tokens() {
  OUT=$("$TEST_SH" "$SKILL/scripts/tokens.sh" "$@" 2>&1)
  CODE=$?
}

adds_requests() {
  setup
  agent aaa
  request aaa 1 500 40000 0 2000
  request aaa 2 1000 8010 34320 2960
  tokens $SESSION aaa
  assert_eq "$CODE" 0
  assert_eq "$OUT" "Reviewer tokens: 49,500 new, 34,300 cached, 5,000 written (1 agent)"
}

big_and_small_numbers() {
  setup
  agent aaa
  request aaa 1 0 1234567 12345678 40
  tokens $SESSION aaa
  assert_eq "$OUT" "Reviewer tokens: 1,234,600 new, 12,345,700 cached, under 100 written (1 agent)"
}

same_request_twice() {
  setup
  agent aaa
  request aaa 1 1000 0 0 10
  request aaa 1 1000 0 0 10
  request aaa 1 1000 0 0 700
  tokens $SESSION aaa
  assert_eq "$OUT" "Reviewer tokens: 1,000 new, 0 cached, 700 written (1 agent)"
}

ignores_results_of_other_tools() {
  setup
  agent aaa
  request aaa 1 1000 0 0 700
  printf '{"type":"user","toolUseResult":{"id":"msg_9","usage":{"input_tokens":50000,"output_tokens":50000}}}\n' >> "$LOGS/agent-aaa.jsonl"
  tokens $SESSION aaa
  assert_eq "$OUT" "Reviewer tokens: 1,000 new, 0 cached, 700 written (1 agent)"
}

includes_sub_agents() {
  setup
  agent aaa
  agent bbb aaa
  request aaa 1 1000 0 0 100
  request bbb 2 2000 0 300 200
  tokens $SESSION aaa
  assert_eq "$OUT" "Reviewer tokens: 3,000 new, 300 cached, 300 written (2 agents)"
}

ignores_other_agents() {
  setup
  agent aaa
  agent ccc
  agent ddd ccc
  request aaa 1 1000 0 0 100
  request ccc 2 9000 0 0 900
  request ddd 3 9000 0 0 900
  tokens $SESSION aaa
  assert_eq "$OUT" "Reviewer tokens: 1,000 new, 0 cached, 100 written (1 agent)"
}

several_main_agents() {
  setup
  agent aaa
  agent ccc
  request aaa 1 1000 0 0 100
  request ccc 2 1000 0 0 100
  tokens $SESSION aaa ccc aaa
  assert_eq "$OUT" "Reviewer tokens: 2,000 new, 0 cached, 200 written (2 agents)"
}

no_logs() {
  setup
  tokens $SESSION aaa
  assert_eq "$CODE" 0
  assert_eq "$OUT" ""
  tokens $SESSION
  assert_eq "$CODE" 0
  assert_eq "$OUT" ""
  tokens
  assert_eq "$CODE" 0
  assert_eq "$OUT" ""
}

unknown_format() {
  setup
  agent aaa
  echo '{"type":"assistant","message":{"id":"msg_1","tokens":5}}' >> "$LOGS/agent-aaa.jsonl"
  echo 'not json' >> "$LOGS/agent-aaa.jsonl"
  tokens $SESSION aaa
  assert_eq "$CODE" 0
  assert_eq "$OUT" ""
}

strange_ids() {
  setup
  tokens '../..' '*'
  assert_eq "$CODE" 0
  assert_eq "$OUT" ""
}

for test in adds_requests big_and_small_numbers same_request_twice ignores_results_of_other_tools \
  includes_sub_agents ignores_other_agents several_main_agents no_logs unknown_format strange_ids; do
  t $test
done
finish
