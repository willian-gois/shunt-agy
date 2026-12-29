---
name: bulk-reader
description: >-
  Delegate reading large files (>350 lines), cross-file exploration (3+ files),
  or bulky log/diff analysis to a lightweight research subagent so raw file
  contents never pollute the main conversation context.
---

# Bulk Reader (Native Antigravity Delegation)

Use this skill whenever you need to understand, extract facts from, or answer
questions about large files (>350 lines), multiple files (3+), or large diffs
without loading raw source text into the primary agent's context window.

## How to Delegate

Call `invoke_subagent` with:

- **`TypeName`**: `"research"` (read-only sandbox, zero side effects)
- **`Model`**:
  - `"flash_lite"` for straightforward extraction (exports, routes, schema fields, line numbers, symbol inventory).
  - `"flash"` for multi-file tracing, control-flow questions, or comparing patterns across files.
- **`Role`**: `"Bulk Code Reader"` (or a specific short role)
- **`Prompt`**: Use the structured template below.

### Prompt Template

```text
Read the following file(s) and answer ONLY the question below:
- <absolute-or-workspace-path-1>
- <absolute-or-workspace-path-2>

Question: <specific question>

Output rules (strict):
- Structured bullets only. No greetings, no preambles, no closing summaries.
- Lead every bullet with the exact symbol name, file path, and line number (`path:line`).
- Use nested bullets for details.
- Skip anything not directly asked.
- Quote exact identifiers, types, and values verbatim.
```

## Follow-Ups and Edits

- **Follow-up questions**: Reuse the subagent with `send_message` if it already
  read the corpus, or launch a fresh `research` subagent for a new set of files.
- **Before editing**: Never edit blindly from a summary. Once the subagent
  returns the exact `path:line` ranges, call `read_file` with `StartLine` and
  `EndLine` covering just the target section.

## When NOT to Delegate

Keep work in the main agent when:
- **Files are small** (`<= 350` lines) — delegation overhead exceeds savings.
- **Surgical edits** — you already know the line range; use `read_file` with `StartLine`/`EndLine`.
- **Deep debugging** — subtle root-cause reasoning needs full primary-model judgment.
- **Architectural decisions** — trade-off analysis stays in the main context.
