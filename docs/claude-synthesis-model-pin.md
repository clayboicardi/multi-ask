# Claude Synthesis Model Pin

Tracks the Claude model used for multi-provider synthesis in `multi-ask.sh` and quarterly review schedule.

## Current pin

- **Model:** `claude-opus-4-8[1m]`
- **Pinned via:** `CLAUDE_SYNTHESIS_MODEL` in `~/.claude/settings.json` env block (global, primary), with matching in-file fallback defaults in `~/.claude/scripts/ask-claude.sh` (`DEFAULT_MODEL`) and `~/.claude/scripts/multi-ask.sh` (`SYNTHESIS_MODEL`)
- **Claude CLI version at pin:** 2.1.149+
- **Context:** Opus 4.8 `[1m]` variant = 1M context window (relevant when synthesizing many provider outputs; both `claude-opus-4-8` and `claude-opus-4-8[1m]` sanity-tested OK against Pro OAuth, `[1m]` chosen to preserve the 1M property)
- **Pinned on:** 2026-05-29
- **Next review:** 2026-08-27

## Review checklist (do these on next-review date)

1. `claude --help | grep -A1 model` — check current model aliases + IDs
2. `claude -p --model <candidate> "say hi"` — sanity-test the candidate against Pro OAuth
3. Compare `claude-opus-4-8[1m]` against any newer GA Opus or higher-tier model
4. If updating: edit default in `~/.claude/scripts/ask-claude.sh` (`DEFAULT_MODEL` line) AND export `CLAUDE_SYNTHESIS_MODEL` in `~/.claude/settings.json` env block to make it global
5. Update **Current pin** above + bump **Next review** by 90 days
6. Note the change in this file's changelog below

## Why pin synthesis explicitly

Synthesis is the most context-heavy and reasoning-heavy step in the multi-provider pipeline — it takes N provider outputs (each potentially thousands of tokens) and produces the unified answer. Using the strongest available Claude model for this step disproportionately matters compared to per-provider model choice. Without an explicit pin, `claude -p` would default to whatever the CLI thinks is "opus" today, which may drift.

## Auto-nag mechanism

If you run an external pin-review reminder (e.g. a scheduled check that reads `**Next review:**` dates from pin files), add this file to its watch list so the review date surfaces automatically. Until then, manual quarterly review.

## Changelog

- **2026-05-29** — Bumped pin `claude-opus-4-7` → `claude-opus-4-8[1m]`. Triggered by Opus 4.8 GA release (anthropic.com/news/claude-opus-4-8), per the documented "update when better models release" policy. Ran review checklist: both `claude-opus-4-8` and `claude-opus-4-8[1m]` sanity-tested OK against Pro OAuth (`claude -p --model … "say hi"`); chose `[1m]` to keep the 1M context window the 4.7 pin relied on. Now pinned primarily via `CLAUDE_SYNTHESIS_MODEL` in `settings.json` env block (alongside existing `CODEX_MODEL`), with in-file fallback defaults bumped in both `ask-claude.sh` and `multi-ask.sh`. Fallback model unchanged (`claude-sonnet-4-6`, still current Sonnet).
- **2026-05-22** — Initial pin at `claude-opus-4-7`. Selected because (a) strongest Claude model for synthesis-reasoning tasks, (b) 1M context window accommodates many-provider fan-outs, (c) by preference: "use Opus 4.7 1M, update when better models release". Pinned in `ask-claude.sh` `DEFAULT_MODEL` line; overridable via `CLAUDE_SYNTHESIS_MODEL` env or `-m` flag.
