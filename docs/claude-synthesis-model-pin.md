# Claude Synthesis Model Pin

Tracks the Claude model used for multi-provider synthesis in `multi-ask.sh` and quarterly review schedule.

## Current pin

- **Model:** `claude-opus-4-7`
- **Pinned via:** `~/.claude/scripts/ask-claude.sh` env `CLAUDE_SYNTHESIS_MODEL`, used by `multi-ask.sh` for synthesis pass
- **Claude CLI version at pin:** 2.1.149+
- **Context:** Opus 4.7 supports up to 1M context window (relevant when synthesizing many provider outputs)
- **Pinned on:** 2026-05-22
- **Next review:** 2026-08-20

## Review checklist (do these on next-review date)

1. `claude --help | grep -A1 model` — check current model aliases + IDs
2. `claude -p --model <candidate> "say hi"` — sanity-test the candidate against Pro OAuth
3. Compare `claude-opus-4-7` against any newer GA Opus or higher-tier model
4. If updating: edit default in `~/.claude/scripts/ask-claude.sh` (`DEFAULT_MODEL` line) AND export `CLAUDE_SYNTHESIS_MODEL` in `~/.claude/settings.json` env block to make it global
5. Update **Current pin** above + bump **Next review** by 90 days
6. Note the change in this file's changelog below

## Why pin synthesis explicitly

Synthesis is the most context-heavy and reasoning-heavy step in the multi-provider pipeline — it takes N provider outputs (each potentially thousands of tokens) and produces the unified answer. Using the strongest available Claude model for this step disproportionately matters compared to per-provider model choice. Without an explicit pin, `claude -p` would default to whatever the CLI thinks is "opus" today, which may drift.

## Auto-nag mechanism

`structural-heartbeat.ps1` Check 8 (codex-model-pin) reads `**Next review:**` dates from pin files. To extend Check 8 to cover this file too, add `~/agent/claude-synthesis-model-pin.md` to its watch list (TODO — extend on next structural-heartbeat refactor, or add a Check 9 specifically). Until then, manual quarterly review.

## Changelog

- **2026-05-22** — Initial pin at `claude-opus-4-7`. Selected because (a) strongest Claude model for synthesis-reasoning tasks, (b) 1M context window accommodates many-provider fan-outs, (c) per Clay's preference: "use Opus 4.7 1M, update when better models release". Pinned in `ask-claude.sh` `DEFAULT_MODEL` line; overridable via `CLAUDE_SYNTHESIS_MODEL` env or `-m` flag.
