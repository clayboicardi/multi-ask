# multi-ask architecture

## Design principles

1. **Headless CLIs over middleware.** Each provider has a stable, well-defined CLI for non-interactive use. Wrap those directly. Avoid orchestration frameworks that introduce state files, IPC, or schema drift.

2. **Background processes for parallelism.** Bash background processes (`&`) + `wait` is sufficient for 3-6 way fan-out. No need for parallel job runners, queue systems, or async frameworks.

3. **Tempfile collection over piping.** Each provider's stdout streams to its own tempfile during execution. Eliminates pipe-buffer issues, races, and out-of-order interleaving. Tempdir is the source of truth.

4. **Optional synthesis, not mandatory.** Fan-out without synthesis is itself useful (compare raw answers). Synthesis is opt-in via `-s` flag because it adds latency and cost.

5. **Fail soft on partial failures.** If 1 of 4 providers fails, the other 3 still produce a useful result. Exit code distinguishes (0 = all OK, 3 = some failed, 2 = all failed).

## Component overview

```
┌─────────────────────────────────────────────────────────┐
│  multi-ask.sh (orchestrator)                            │
│  - Arg parsing + prompt resolution                      │
│  - Tempdir setup                                        │
│  - Background-spawn N providers                         │
│  - wait + result collection                             │
│  - Optional synthesis via ask-claude.sh                 │
└──────┬───────────────┬────────────┬───────────────┬─────┘
       │               │            │               │
       ▼               ▼            ▼               ▼
┌─────────────┐ ┌─────────────┐ ┌─────────────┐ ┌────────────┐
│ ask-claude  │ │ ask-codex   │ │ ask-gemini  │ │ ask-ollama │
│ claude -p   │ │ codex exec  │ │ gemini -p   │ │ POST /api  │
│ OAuth Max   │ │ OAuth Pro   │ │ OAuth       │ │ localhost  │
└─────────────┘ └─────────────┘ └─────────────┘ └────────────┘
```

`ask-cerebras.sh` (Cerebras HTTP API, opt-in 5th provider via `CEREBRAS_API_KEY`) composes the same way but is not in the default fan; add it with `-p ...,cerebras`.

## Provider-specific gotchas (load-bearing knowledge)

### ask-claude.sh
- **DO NOT use `--bare`** — if your env sets `OCTOPUS_DISABLE_BARE=1` (bare mode breaks OAuth chains). Use plain `claude -p --model X --fallback-model Y`.
- **SessionEnd hook stderr noise** — when invoked as a subprocess, claude -p emits `SessionEnd hook [bun run ${CLAUDE_PLUGIN_ROOT}/hooks/session-end.ts] failed: Hook cancelled` on stderr. This is plugin-system bleed-through; the response is captured fine. Ignore.
- **1M context** — claude-opus-4-8[1m] supports up to 1M context window. Useful when synthesizing many provider outputs. No special flag needed.

### ask-codex.sh
- **Banner-stripping required** — `codex exec` emits workdir/model/session-id metadata before the response, and tokens-used after. Use awk to extract between `^codex$` line and `^tokens used` line.
- **Sandbox defaults to `read-only`** — safe for synthesis-style prompts. Use `workspace-write` if codex needs to write files (not typical for multi-ask use).
- **Pro OAuth via `~/.codex/auth.json`** — works regardless of `OPENAI_API_KEY` env var (ignored if unset). `auth_mode: chatgpt` in auth.json signals OAuth.

### ask-ollama.sh
- **DO NOT use `ollama run`** — emits TUI cursor escape codes (`[?25l[?25h`) even when piped. Use HTTP API `POST /api/generate` with `{stream:false, think:false}` and `jq -r .response`.
- **`OLLAMA_HOST=0.0.0.0:11434`** is a bare host:port, NO scheme. Probe via hardcoded `http://localhost:11434` and only honor `OLLAMA_HOST` env if it has a scheme.
- **15B params combined cap** — a common local-model size cap (set in your CLAUDE.md if you use one): don't run more than 15B params combined across simultaneous local models. Default qwen3:14b is the upper bound.

### ask-gemini.sh
- Pre-existing script (predates multi-ask). Maintained verbatim.
- **Daily quota** — Gemini Pro has a daily quota that can be exhausted. When hit, falls back to free tier or errors. Reset is typically PT midnight.
- **CLI sunset** — the standalone `gemini` CLI is being retired for consumer tiers around mid-2026 (≈2026-06-18) in favor of the Antigravity CLI (`agy`); if you depend on Gemini, plan to point `ask-gemini.sh` at `agy`.

### ask-cerebras.sh
- **OpenAI-compatible HTTP API** — POST to `https://api.cerebras.ai/v1/chat/completions` with `Authorization: Bearer $CEREBRAS_API_KEY`; parse with `jq -r '.choices[0].message.content'` (same JSON-envelope pattern as ollama).
- **Opt-in, not in the default fan** — a free, fast, architecturally-independent extra voice. Add it explicitly (`-p claude,codex,gemini,cerebras`); it is not in `MULTI_ASK_PROVIDERS` by default.
- **`CEREBRAS_API_KEY` required** — the script fails fast (exit 3) if the key is unset. Default model `zai-glm-4.7` (override via `CEREBRAS_MODEL` or `-m`).

## Sync pattern (project ↔ runtime)

The project folder (`~/Projects/multi-ask/`) is the canonical source. Runtime files at `~/.claude/scripts/` are deployed copies.

**Edit-deploy cycle:**
1. Edit in `~/Projects/multi-ask/scripts/`
2. Run `bash install.sh` from project root
3. Test via `~/.claude/scripts/multi-ask.sh ...`
4. Commit changes in project folder

**Drift detection:**
Run `bash check-sync.sh` (if present) to diff project vs deployed. Future enhancement: pre-commit hook that runs this automatically.

## Exit codes (multi-ask.sh)

| Code | Meaning |
|---|---|
| 0 | All providers responded; synthesis (if requested) succeeded |
| 1 | Usage / configuration error |
| 2 | All providers failed |
| 3 | Some providers failed (partial success) |
| 4 | Synthesis failed (providers may have succeeded) |

## Logging

All providers + orchestrator log to `~/agent/logs/`:
- `claude-calls.log`
- `codex-calls.log`
- `gemini-calls.log`
- `ollama-calls.log`
- `multi-ask.log`

Log format: `[timestamp] [run-id] START/END detail`

## Synthesis prompt template

When `-s` is provided, multi-ask.sh builds a synthesis prompt from a fixed template:

```
You are synthesizing perspectives from multiple independent AI providers on the same question.

ORIGINAL QUESTION: <prompt>

PROVIDER RESPONSES:
=== claude === <response>
=== codex === <response>
...

YOUR TASK:
1. Lead with synthesized answer (consensus)
2. Then DISAGREEMENTS (marked with ⚠)
3. Then UNIQUE INSIGHTS (per-provider distinctive value)
4. Then YOUR ADDITION (synthesizer's own perspective)

Be terse, structured, no preamble. Markdown headers.
```

This template is hardcoded in `scripts/multi-ask.sh` lines ~190-210. To customize, edit the template directly (no config file abstraction needed for v1).

## Per-wrapper synthesis instructions (`-P FILE` flag)

Wrapper skills (Phase 1) each require a different synthesis prompt. Rather than fork `multi-ask.sh` per wrapper, the orchestrator accepts a `-P FILE` flag that replaces the default "YOUR TASK" block. The wrapper skill writes its instructions to a tmpfile and passes it via `-P`.

If `-P` is omitted, `multi-ask.sh` uses its default synthesis template (consensus / disagreements / unique insights / synthesizer addition).

This keeps `multi-ask.sh` the single source of synthesis orchestration while allowing arbitrary output-shape customization per wrapper.

## Future direction

- **v0.2 (shipped 2026-05-22):** Phase 1 slash-skills — multi-research, multi-prior-art, multi-decide, multi-falsify, multi-diff-review, multi-freshness-check. See `skills/<name>/SKILL.md` for each.
- **v0.3 (shipped 2026-05-23):** Phase 2 CLAUDE.md Decision Matrix for auto-routing. Source: `docs/decision-matrix.md`. 15 task-pattern rows + 3-tier default vocabulary (Solo / Offer fan-out / Fan-out on explicit request) + 4 override heuristics including stakes calibration + Sovereignty rule for sensitive content + store-after policy. Patched into `~/.claude/CLAUDE.md` after `## Multi-Model Routing`.
- **v0.4 (shipped 2026-05-23):** Phase 3 superpowers integration — added multi-brainstorm (composes superpowers:brainstorming + divergent fan) and multi-debug (escalation when superpowers:systematic-debugging stalls). CLAUDE.md gained Composition Patterns table documenting which superpowers skills compose with /multi:* wrappers. Honest analysis showed most superpowers skills (TDD, receiving-review, SDD, finishing-branch, git-worktrees, verification-before-completion) do NOT benefit from multi-provider wrapping — skipped explicitly.
- **v0.5 (shipped 2026-05-23):** Phase 4 — multi-doctor 6-category diagnostics (providers / auth / models / smoke / skills / logs) + full octo plugin uninstall. Octo deprecated; /multi:* wrappers + multi-ask.sh + Decision Matrix + multi-doctor own the multi-provider orchestration role.
- **v1.0:** OSS public release candidate

## Non-goals

- **Not an orchestration framework.** No DAG, no retries, no circuit breakers. Bash + tempfiles only.
- **Not a research synthesis tool per se.** It's a multi-provider primitive. Synthesis is opt-in.
- **Not provider-agnostic in the abstract sense.** Each `ask-*.sh` is hand-tuned to the provider's CLI quirks. Adding a new provider means a new `ask-*.sh` file.
