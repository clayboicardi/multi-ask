---
name: multi-doctor
description: Environment diagnostics for the multi-ask stack. Runs structured checks across providers (ask-{claude,codex,gemini,ollama}.sh + multi-ask.sh present/executable), auth (claude CLI, codex auth.json, gemini CLI, ollama daemon), model pins (OCTOPUS_CODEX_MODEL / CLAUDE_SYNTHESIS_MODEL / OLLAMA_MODEL env), end-to-end smoke test, wrapper skills deployed (all 9 /multi:* skills), and log file health. Use when something feels off in the multi-ask stack, after install changes, before a high-stakes session, or as a periodic sanity check. Replaces /octo:doctor post-Phase-4 octo deprecation.
---

# multi:doctor — Multi-ask stack diagnostics

## When to use this skill

- Something in the multi-ask stack is misbehaving (a wrapper isn't triggering, multi-ask.sh is failing, providers seem missing)
- After running `bash ~/Projects/multi-ask/install.sh` to verify deploy was clean
- Before a high-stakes session that will depend on multi-provider routing (matrix work, decision-locking, falsification of a critical proposal)
- Periodic sanity check (weekly, or after Gemini quota reset, or after env var changes)
- Replaces the role of `/octo:doctor` post-octo-deprecation (Phase 4 of multi-ask migration)

## Invocation

Direct shell invocation:

```bash
~/.claude/scripts/multi-doctor.sh           # full run, colored output
~/.claude/scripts/multi-doctor.sh --quiet   # only show warns/fails
~/.claude/scripts/multi-doctor.sh --no-smoke # skip smoke test (faster)
~/.claude/scripts/multi-doctor.sh --json    # JSON output (machine-readable)
```

## What gets checked

| Category | Checks |
|---|---|
| **providers** | ask-{claude,codex,gemini,ollama}.sh present + executable; multi-ask.sh present + executable |
| **auth** | claude CLI on PATH; `~/.codex/auth.json` present w/ `chatgpt` mode; gemini CLI on PATH; ollama daemon HTTP API at localhost:11434 |
| **models** | OCTOPUS_CODEX_MODEL set; CLAUDE_SYNTHESIS_MODEL set; OLLAMA_MODEL set |
| **smoke** | multi-ask.sh end-to-end test with `-p ollama` (local, no quota risk, ~5-30s) returning exit 0 and "OK" body |
| **skills** | All 9 wrapper SKILL.md files present at `~/.claude/skills/multi-*/` with valid frontmatter (multi-{research,prior-art,decide,falsify,diff-review,freshness-check,brainstorm,debug,doctor}) |
| **logs** | `~/agent/logs/{multi-ask,claude-calls,codex-calls,gemini-calls,ollama-calls}.log` present + recent (<24h) |

## Output shape

Default human-readable: per-category sections with pass (✓) / warn (⚠) / fail (✗) per check, followed by summary line with counts.

```
━━━ providers ━━━
  ✓ ask-claude.sh: Present + executable
  ✓ ask-codex.sh: Present + executable
  ...

━━━ Summary ━━━
  Total: 22
  Pass: 18  Warn: 3  Fail: 1
```

JSON mode (`--json`) emits `{"results":[{"name":..., "category":..., "status":..., "message":...},...]}` for scripting.

## Exit codes

- `0` — no fails (warns OK)
- `1` — at least one fail

## Interpreting results

- **Pass**: check passed cleanly, no action needed
- **Warn**: degraded state but functional (e.g., gemini quota exhausted → still works without web grounding; OLLAMA_MODEL env unset → script default used)
- **Fail**: blocking issue — multi-ask stack won't function correctly. Address before relying on the wrapper.

Common warn scenarios:
- `gemini-cli` warn → gemini quota possibly exhausted; multi-ask falls back to `-p claude,codex,ollama` per Decision Matrix
- `ollama-daemon` warn → ollama service stopped; restart via `ollama serve` (background)
- `*-model-pin` warns → env var not set; script default applies (usually fine)
- `*.log` stale warn → no recent multi-ask use; not an error, just informational

Common fail scenarios:
- `ask-*.sh` missing/not executable → install.sh wasn't run or failed; rerun `bash ~/Projects/multi-ask/install.sh`
- `smoke-test` fail → check the detail line; likely ollama isn't running OR multi-ask.sh has a syntax error

## When CC should suggest running multi-doctor

Proactively suggest `multi-doctor` when:
- A `/multi:*` wrapper invocation just failed with exit > 0 and the error is opaque
- User reports "multi-ask isn't working" / "the providers seem off" / "did something break"
- After install.sh runs and Clay asks "is it deployed correctly?"
- During session onboarding when CC needs to confirm stack health for high-stakes work
