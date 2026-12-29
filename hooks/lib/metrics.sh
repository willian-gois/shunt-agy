#!/usr/bin/env bash
# Shared append-only JSONL metrics helper for shunt-agy hooks.
# Never fails or prints to stdout/stderr — metrics must never break a hook.

shunt_metrics_path() {
  if [ -n "${SHUNT_METRICS_FILE:-}" ]; then
    printf '%s' "$SHUNT_METRICS_FILE"
  elif [ -n "${PLUGIN_DATA:-}" ]; then
    printf '%s/metrics.jsonl' "${PLUGIN_DATA%/}"
  else
    printf '%s/shunt-agy/metrics.jsonl' "${XDG_DATA_HOME:-$HOME/.local/share}"
  fi
}

shunt_log_metric() {
  [ "${SHUNT_METRICS_DISABLED:-0}" = "1" ] && return 0

  local event="$1"
  local tool="$2"
  local command_name="$3"
  local file_path="$4"
  local lines="$5"
  local bytes="$6"
  local est_tokens="$7"
  local threshold="$8"
  local conversation_id="$9"
  local cwd="${10}"
  local model_name="${11}"

  local metrics_file metrics_dir ts
  metrics_file="$(shunt_metrics_path)"
  metrics_dir="$(dirname "$metrics_file")"
  ts="$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || printf '')"

  mkdir -p "$metrics_dir" 2>/dev/null || return 0

  jq -nc \
    --arg ts "$ts" \
    --arg event "$event" \
    --arg tool "$tool" \
    --arg command "$command_name" \
    --arg path "$file_path" \
    --argjson lines "${lines:-0}" \
    --argjson bytes "${bytes:-0}" \
    --argjson estimatedTokens "${est_tokens:-0}" \
    --argjson threshold "${threshold:-350}" \
    --arg conversationId "$conversation_id" \
    --arg cwd "$cwd" \
    --arg modelName "$model_name" \
    '{
      ts: $ts,
      event: $event,
      tool: $tool,
      command: (if $command == "" then null else $command end),
      path: $path,
      lines: $lines,
      bytes: $bytes,
      estimatedTokens: $estimatedTokens,
      threshold: $threshold,
      conversationId: $conversationId,
      cwd: $cwd,
      modelName: $modelName
    }' >> "$metrics_file" 2>/dev/null || true
}
