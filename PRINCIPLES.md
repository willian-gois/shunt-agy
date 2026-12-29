# Token-Saving & Context-Hygiene Principles (`shunt-agy`)

This document captures the engineering principles behind `shunt-agy` (inspired by Spotify's `shunt` plugin and adapted to Antigravity's native primitives).

---

## 1. Context Hygiene Matters More Than Raw Token Count

The real cost of dumping a 2,000-line file into the primary agent's context is not just that single tool call — it is **compounding cost**:

- Every subsequent turn re-sends the full conversation history.
- Noise in the context window degrades primary-model reasoning quality and forces earlier compactions (`/compact`), risking loss of key decisions.

**Rule:** Keep the primary model's context focused on **decisions, structured facts, and surgical code slices** — never raw dumps of full files or verbose logs.

---

## 2. Hard Gates (`PreToolUse`) Beat Prompt Suggestions

Writing *"avoid reading large files"* in `AGENTS.md` or `GEMINI.md` is unreliable: under task pressure, models routinely fall back to full `read_file` or `cat`.

**Rule:** Enforce the policy as a **deterministic runtime gate** (`PreToolUse` hook):
- Block the anti-pattern at the source (`{"decision": "deny", "reason": "..."}`).
- Include actionable recovery instructions in the denial message (delegate via `bulk-reader` or re-read with `StartLine`/`EndLine`).
- The model doesn't need to "remember" the policy — the runtime guarantees it.

---

## 3. Close Escape Hatches Without Blocking Surgical Reads

Blocking only `read_file` pushes the agent to bypass via shell (`cat file.ts`). Conversely, blocking all reads blindly breaks normal editing workflows.

**Rule:**
- **Deny:** `read_file` without `StartLine`/`EndLine`/`ByteOffset` on text files above the threshold (`350` lines), and unpiped `cat`/`less`/`more`/`nl`/`bat` (or oversized `head`/`tail`) on large files.
- **Always allow:**
  - `read_file` with `StartLine` or `EndLine` (surgical reads).
  - Piped commands (`cat file | grep ...`) and output redirections (`cat a > b`).
  - Bounded `head`/`tail` within the threshold (e.g., `head -n 50`).
  - Small files (`<= 350` lines), binary/media files, and nonexistent files (so the tool surfaces the real error).

---

## 4. Model Tiering: Separate I/O From Reasoning

Scanning 4,000 lines to list routes, exports, or call sites is **I/O and extraction**, not deep reasoning.

**Rule:**
- **Primary model:** architecture, debugging, design trade-offs, critical review, and surgical edits.
- **Lightweight workers (`flash_lite` / `flash` via `invoke_subagent`):**
  - `research` (`flash_lite`): direct extraction (exports, routes, symbols, line numbers).
  - `research` (`flash`): cross-file tracing across 3+ files and pattern comparison.
  - `self` (`flash`): predictable boilerplate generation written directly to disk.

---

## 5. Structured Compression Contract on Return

If a subagent returns a 3-page essay summarizing a file, much of the context savings is lost.

**Rule:** The `bulk-reader` prompt enforces a dense, verifiable return format:
- Structured bullets only (no greetings, preambles, or closing summaries).
- Every bullet leads with **symbol + `path:line`**.
- Answer strictly what was asked.

This lets the primary model jump straight to the exact slice via `read_file(StartLine, EndLine)` when it is time to edit.

---

## 6. Direct-to-Disk Boilerplate With a Mandatory Reference

Generating 500 lines of unit tests or stubs in the primary model's turn burns expensive output tokens and leaves 500 lines sitting in conversation history.

**Rule (`code-writer`):**
- The worker subagent (`self` on `flash`) writes **directly to disk** (`write_file`) and replies only with a compact summary (path, line count, symbols/test cases created, and any `TODO`s).
- **A reference file is mandatory:** never delegate code generation from a bare spec alone without anchoring style, imports, and conventions to an existing file in the repo.
- The primary model verifies (tests/lint) and makes surgical edits for the remaining 5–20% requiring deep judgment.

---

## 7. Explicit Non-Delegation Boundaries

Delegating everything adds latency overhead and hurts quality. Never delegate:
1. **Small files (`<= 350` lines):** delegation overhead exceeds savings.
2. **Subtle debugging:** root-cause analysis requires primary-model reasoning.
3. **Surgical edits:** when you already know the line range, read that slice directly.
4. **Architectural decisions and security-critical code** (auth, permissions, complex domain logic).

---

## 8. Deterministic Hook Evals

Hooks execute on the critical path of **every** matching tool call. A silent bug breaks workflows or quietly fails open.

**Rule:** Maintain a fast, deterministic test suite (`evals/run.sh`) that pipes real protojson payloads into each hook's `stdin` and validates strict `decision` (`allow` vs `deny`) and schema compliance with zero LLM calls and zero network access.

---

## 9. Honest Observability (Append-Only, Deduplicated, Net)

Naive token-savings counters easily inflate numbers (for instance, counting twice when an agent tries `read_file` and then retries with `cat` on the same file).

**Rule:**
- **Zero-friction collection:** append one JSON line per event (`metrics.jsonl`) with silent failure so logging never breaks or slows down a hook.
- **Deduplication by `(conversationId, path)`:** distinguish total guard interventions from unique files shunted.
- **Gross vs. net:** also record surgical follow-up reads (`StartLine`/`EndLine`) on large files to estimate net savings (`blocked − surgically read`), while exposing `--json` output ready for any future dashboard.
