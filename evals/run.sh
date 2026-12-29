#!/usr/bin/env bash
# Deterministic test suite for shunt-agy PreToolUse hooks and metrics CLI (zero LLM tokens).

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
FIXTURES_DIR="$ROOT_DIR/evals/fixtures"

passed=0
failed=0

assert_eq() {
  local label="$1"
  local expected="$2"
  local actual="$3"
  if [ "$actual" = "$expected" ]; then
    printf '  PASS  %s\n' "$label"
    passed=$((passed + 1))
  else
    printf '  FAIL  %s (expected=%s actual=%s)\n' "$label" "$expected" "$actual"
    failed=$((failed + 1))
  fi
}

run_suite() {
  local suite_name="$1"
  local hook_script="$2"
  local eval_file="$3"

  printf '\n== %s ==\n' "$suite_name"

  local count
  count="$(jq 'length' "$eval_file")"

  for ((i = 0; i < count; i++)); do
    local name expected payload env_min_lines output actual extra_keys
    name="$(jq -r ".[$i].name" "$eval_file")"
    expected="$(jq -r ".[$i].expected" "$eval_file")"
    env_min_lines="$(jq -r ".[$i].env.SHUNT_MIN_LINES // empty" "$eval_file")"
    payload="$(jq -c ".[$i].input" "$eval_file" | sed "s|{{FIXTURES}}|$FIXTURES_DIR|g")"

    if [ -n "$env_min_lines" ]; then
      output="$(printf '%s' "$payload" | SHUNT_METRICS_DISABLED=1 SHUNT_MIN_LINES="$env_min_lines" "$hook_script")"
    else
      output="$(printf '%s' "$payload" | SHUNT_METRICS_DISABLED=1 "$hook_script")"
    fi

    actual="$(printf '%s' "$output" | jq -r '.decision // "INVALID_JSON"' 2>/dev/null || printf 'INVALID_JSON')"

    # Verify strict protojson contract: only allowed keys (decision, reason)
    extra_keys="$(printf '%s' "$output" | jq -r 'keys - ["decision", "reason"] | length' 2>/dev/null || printf '1')"

    if [ "$actual" = "$expected" ] && [ "$extra_keys" = "0" ]; then
      printf '  PASS  %s\n' "$name"
      passed=$((passed + 1))
    else
      printf '  FAIL  %s (expected=%s actual=%s extra_keys=%s output=%s)\n' \
        "$name" "$expected" "$actual" "$extra_keys" "$output"
      failed=$((failed + 1))
    fi
  done
}

run_metrics_suite() {
  printf '\n== metrics collector & shunt-stats CLI ==\n'

  local tmp_metrics
  tmp_metrics="$(mktemp /tmp/shunt-agy-metrics-XXXXXX.jsonl)"
  trap 'rm -f "${tmp_metrics:-}"' RETURN

  # 1. Full read_file deny on large-file.txt
  printf '{"conversationId":"conv-1","cwd":"%s","modelName":"neon","toolCall":{"name":"read_file","args":{"Path":"%s/large-file.txt"}}}' \
    "$FIXTURES_DIR" "$FIXTURES_DIR" \
    | SHUNT_METRICS_FILE="$tmp_metrics" "$ROOT_DIR/hooks/check-file-size" >/dev/null

  # 2. Retry via cat on the same file in the same conversation (should be deduplicated in grossTokensBlocked)
  printf '{"conversationId":"conv-1","cwd":"%s","modelName":"neon","toolCall":{"name":"run_command","args":{"CommandLine":"cat large-file.txt"}}}' \
    "$FIXTURES_DIR" \
    | SHUNT_METRICS_FILE="$tmp_metrics" "$ROOT_DIR/hooks/check-bash-read" >/dev/null

  # 3. Follow-up targeted read_file (20 lines) on the same file in the same conversation
  printf '{"conversationId":"conv-1","cwd":"%s","modelName":"neon","toolCall":{"name":"read_file","args":{"Path":"%s/large-file.txt","StartLine":1,"EndLine":20}}}' \
    "$FIXTURES_DIR" "$FIXTURES_DIR" \
    | SHUNT_METRICS_FILE="$tmp_metrics" "$ROOT_DIR/hooks/check-file-size" >/dev/null

  local stats_json
  stats_json="$("$ROOT_DIR/scripts/shunt-stats" --file "$tmp_metrics" --json)"

  assert_eq "records 2 total interventions" "2" "$(printf '%s' "$stats_json" | jq -r '.totalInterventions')"
  assert_eq "deduplicates to 1 unique shunted file" "1" "$(printf '%s' "$stats_json" | jq -r '.uniqueShuntedFiles')"
  assert_eq "tracks 1 read_file intervention" "1" "$(printf '%s' "$stats_json" | jq -r '.byTool.read_file')"
  assert_eq "tracks 1 run_command intervention" "1" "$(printf '%s' "$stats_json" | jq -r '.byTool.run_command')"
  assert_eq "tracks 1 targeted follow-up read" "1" "$(printf '%s' "$stats_json" | jq -r '.targetedReadEventsOnShunted')"

  local gross raw targeted net expected_net
  gross="$(printf '%s' "$stats_json" | jq -r '.grossTokensBlocked')"
  raw="$(printf '%s' "$stats_json" | jq -r '.rawTokensBlocked')"
  targeted="$(printf '%s' "$stats_json" | jq -r '.targetedReadTokensOnShunted')"
  net="$(printf '%s' "$stats_json" | jq -r '.estimatedNetTokensSaved')"
  expected_net=$((gross - targeted))

  assert_eq "rawTokensBlocked is 2x grossTokensBlocked on duplicate retry" "$((gross * 2))" "$raw"
  assert_eq "estimatedNetTokensSaved equals gross minus targeted follow-up" "$expected_net" "$net"
}

run_suite "read_file hook (check-file-size)" "$ROOT_DIR/hooks/check-file-size" "$ROOT_DIR/evals/read-hook-evals.json"
run_suite "run_command hook (check-bash-read)" "$ROOT_DIR/hooks/check-bash-read" "$ROOT_DIR/evals/bash-hook-evals.json"
run_metrics_suite

printf '\nSummary: %d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
