# shunt-agy

A native **Antigravity** plugin that protects your primary model's context window by blocking full reads of large files and shunting I/O-heavy work (bulk reading and boilerplate generation) to lightweight subagents (`flash_lite` / `flash`) — **with zero external API keys and full sandbox compatibility**.

Inspired by Spotify's [`shunt`](https://github.com/spotify/portal-ai-plugins/tree/main/plugins/shunt) plugin, reimplemented for Antigravity's native plugin manifest, `PreToolUse` hooks, and `invoke_subagent` primitives.

> Read [PRINCIPLES.md](./PRINCIPLES.md) for the context-hygiene and token-saving principles behind this plugin.

---

## How It Works (3 Layers)

1. **Hard Gate (`hooks.json` + `hooks/`):**
   - `check-file-size` (`PreToolUse` on `read_file`): blocks (`decision: "deny"`) full-file reads above `SHUNT_MIN_LINES` (default: `350`) when `StartLine`, `EndLine`, and `ByteOffset` are not set. Surgical reads and binary/media files pass through.
   - `check-bash-read` (`PreToolUse` on `run_command`): blocks `cat`, `less`, `more`, `nl`, `bat` (and unbounded or oversized `head`/`tail`) on large files when not piped (`|`) or redirected (`>`). Filtered commands (`cat file | grep ...`) pass through.
2. **Delegation Skills (`skills/`):**
   - `bulk-reader`: guides the agent to delegate large/multi-file reads via `invoke_subagent` (`TypeName: "research"`, `Model: "flash_lite"` or `"flash"`), requiring concise structured bullets with `path:line` references.
   - `code-writer`: guides the agent to delegate predictable boilerplate (>80% derivable from an existing file) via `invoke_subagent` (`TypeName: "self"`, `Model: "flash"`) with a **mandatory reference file**, writing directly to disk.
3. **Metrics & Deterministic Evals (`scripts/` + `evals/`):**
   - Append-only JSONL metrics collector inside the hooks + `scripts/shunt-stats` CLI (`--days`, `--project`, `--json`).
   - Local bash + JSON eval suite that tests both hooks and metrics aggregation against real fixtures with zero LLM tokens.

---

## Directory Structure

```text
shunt-agy/
├── plugin.json                 # Native Antigravity plugin manifest
├── hooks.json                  # PreToolUse hook registration (at plugin root)
├── PRINCIPLES.md               # Context-hygiene and token-saving principles
├── README.md
├── hooks/
│   ├── lib/metrics.sh          # Append-only JSONL metrics helper
│   ├── check-file-size         # Guard for read_file
│   └── check-bash-read         # Guard for run_command
├── scripts/
│   └── shunt-stats             # Metrics CLI (terminal summary + --json)
├── skills/
│   ├── bulk-reader/SKILL.md    # Read delegation to research subagent
│   └── code-writer/SKILL.md    # Boilerplate delegation to self subagent
└── evals/
    ├── run.sh                  # Deterministic hook & metrics test runner
    ├── read-hook-evals.json    # Test cases for check-file-size
    ├── bash-hook-evals.json    # Test cases for check-bash-read
    └── fixtures/
        ├── small-file.txt      # Small file (<= 350 lines)
        └── large-file.txt      # Large file (> 350 lines)
```

---

## Prerequisites

- `bash`, `jq`, and `python3` installed on your machine.
- Antigravity CLI (`agy`).

---

## Installation

### 1. Validate the plugin

```bash
agy plugin validate . --strict
```

### 2. Install

**Option 1 — Via `agy plugin install`:**
```bash
agy plugin install /path/to/shunt-agy
```

**Option 2 — Via `plugins.json` (in-place, tracks local edits):**

Add to `~/.gemini/config/plugins.json` (global) or `.agents/plugins.json` (workspace):
```json
{
  "entries": [
    {
      "path": "/path/to/parent-dir",
      "include_only": ["shunt-agy"]
    }
  ]
}
```

---

## Configuration

| Variable | Default | Description |
| :--- | :--- | :--- |
| `SHUNT_MIN_LINES` | `350` | Line count above which full `read_file` calls and unpiped `cat`/`less`/`more`/`nl`/`bat` commands are denied. |
| `SHUNT_METRICS_FILE` | `$PLUGIN_DATA/metrics.jsonl` or `~/.local/share/shunt-agy/metrics.jsonl` | Path to the append-only JSONL metrics log. |
| `SHUNT_METRICS_DISABLED` | `0` | Set to `1` to disable metric recording in hooks. |

---

## Token-Savings Metrics (`shunt-stats`)

Each block (`deny`) and each subsequent surgical read (`targeted_read`) on a large file appends a single JSON line to the metrics log (failing silently on any I/O error so hooks are never disrupted).

```bash
# Overall summary (all-time)
./scripts/shunt-stats

# Last 7 days or filtered by workspace path
./scripts/shunt-stats --days 7
./scripts/shunt-stats --project my-repo

# Structured JSON output (ready for dashboards or pipelines)
./scripts/shunt-stats --json
```

The CLI deduplicates repeated retries on the same `(conversationId, path)` and subtracts surgical follow-up reads (`StartLine`/`EndLine`) on that file to report both **gross tokens blocked** and **estimated net tokens saved**.

---

## Running Evals

```bash
bash evals/run.sh
```
