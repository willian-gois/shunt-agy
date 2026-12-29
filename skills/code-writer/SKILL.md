---
name: code-writer
description: >-
  Delegate predictable boilerplate code generation (>80% derivable from an
  existing reference file) to a lightweight subagent that writes directly to
  disk, keeping generated bulk out of the main conversation context. Use for
  unit tests, CRUD/config stubs, type definitions, and repetitive scaffolding.
---

# Code Writer (Native Antigravity Delegation)

Use this skill when generating boilerplate where >80% of the structure,
conventions, imports, and style can be inferred from an existing **reference
file** in the repository.

## Mandatory Requirement: Always Pass a Reference File

Never delegate code generation from a bare spec alone. Without a reference file,
a lightweight model produces context-free code that clashes with project
conventions. Always identify at least one existing file in the repo whose
patterns the new file must match.

## How to Delegate

Call `invoke_subagent` with:

- **`TypeName`**: `"self"` (needs write tools to write directly to disk)
- **`Model`**: `"flash"`
- **`Role`**: `"Boilerplate Code Writer"`
- **`Prompt`**: Use the template below.

### Prompt Template

```text
Generate a new file on disk matching the exact patterns, naming, imports, and
style of the reference file.

- Reference file (read first): <path/to/reference-file>
- Additional context file(s) (optional): <path/to/source-under-test>
- Target output path: <path/to/target-file>
- Spec: <concise, concrete specification of what to generate>

Rules:
1. Write the file directly to the target path using write_file.
2. Match the reference file's conventions verbatim (formatting, helpers, assertions, error handling).
3. Do NOT paste the generated file contents back in your reply.
4. Reply ONLY with a compact summary:
   - Target path and line count
   - List of exported symbols / test cases created
   - Any assumptions or TODOs needing review
```

## After Generation

1. Run the project's typecheck / linter / test command to verify the generated file.
2. Inspect only the sections that need judgment (using targeted `read_file` with `StartLine`/`EndLine`) and apply surgical edits for the remaining 5-20%.

## When NOT to Delegate

- Core domain logic, tricky algorithms, security/auth paths, or non-obvious refactors.
- Small files (< 80 lines) where writing directly is faster than delegating.
- Green-field code with no reference file to anchor conventions.
