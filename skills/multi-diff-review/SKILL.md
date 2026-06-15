---
name: multi-diff-review
description: Pre-commit local gate — multi-provider parallel code review of staged git diff. Fans to claude + codex (skip gemini, less code-shaped; skip ollama by default). Synthesis surfaces correctness/security disagreements only; outputs LGTM and exits if all reviewers agree. Use as a 30-second pre-commit gate before pushing nontrivial changes. Triggers on "review my diff", "check this before I commit", "what could break in my staged changes", or proactively after the operator stages a nontrivial set of changes.
---

# multi:diff-review — Multi-reviewer local code review gate

## When to use this skill

- You have staged changes and are about to commit/push
- Pre-PR review (faster + cheaper than a full PR-review tool that posts PR comments)
- Code changes in any project, or the multi-ask scripts themselves
- NOT for: full PR review with line comments (use a dedicated PR-review tool for that)

## Fan pattern

Default: **claude + codex** (2-way). Ollama excluded by default — small models miss subtle bugs. Add ollama via `-p claude,codex,ollama` for cheap sanity passes on simple diffs.

Gemini also excluded — less code-shaped than claude/codex, slower for review work.

## Invocation pattern

Use the helper script:

```bash
~/.claude/scripts/multi-diff-review.sh
```

Or for unstaged review:
```bash
~/.claude/scripts/multi-diff-review.sh --unstaged
```

Or for a specific commit/range:
```bash
~/.claude/scripts/multi-diff-review.sh --commit HEAD~1..HEAD
```

The helper:
1. Captures the diff
2. Exits with "No diff to review" if empty (no-op early-exit, exit 0)
3. Writes prompt + synthesis-instructions tmpfiles
4. Calls multi-ask.sh -p claude,codex -s -P <synth>
5. Emits LGTM and stops if reviewers agree, otherwise emits the disagreement-focused synthesis

## Output shape

If LGTM: a single "LGTM" line. Present that as-is to the operator.

If issues raised: lead with PRIORITY-sorted list. Cite file:line refs. Skip provider attribution unless DISAGREEMENTS section requires it.

Recommend next action: "Address issues then re-run, or commit if intentional."

## Exit code handling

Same as `multi:research`. Note: an "all reviewers happy" outcome still exits 0; LGTM is in the synthesis output, not the exit code.
