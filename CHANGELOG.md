# Changelog

All notable changes to multi-ask documented here. Format based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [0.1.0] — 2026-05-22

### Added — Phase 0
- `scripts/ask-codex.sh` — Codex CLI wrapper (Pro OAuth, gpt-5.5 default, banner-stripping)
- `scripts/ask-claude.sh` — Claude CLI wrapper (claude-opus-4-7 default, sonnet fallback, NO --bare)
- `scripts/ask-ollama.sh` — Ollama HTTP API wrapper (clean JSON, no TUI escapes, qwen3:14b default)
- `scripts/ask-gemini.sh` — Pre-existing Gemini wrapper (carried forward)
- `scripts/multi-ask.sh` — Parallel fan-out orchestrator with optional Claude synthesis
- `docs/claude-synthesis-model-pin.md` — Quarterly model review tracker
- `docs/handoffs/handoff-multi-provider-phases-1-to-4_2026-05-22.md` — Phase 1-4 build plan for fresh session

### Validated
- 4/4 providers respond in ~25 seconds (claude + gemini + codex + ollama)
- Synthesis genuinely sharper than any individual response
- Exit codes work (0/1/2/3/4)
- Tempfile collection works
- Logs flow to `~/agent/logs/`

### Architecture decisions
- Bash + tempfiles over async framework (simplicity, debugability)
- Headless CLIs over middleware (octo experience proved orchestration frameworks are fragile)
- Synthesis opt-in via `-s` flag (latency cost, not always needed)
- Per-provider script files (not one monolithic dispatcher — easier to hand-tune CLI quirks)
- Project canonical sources + `install.sh` deploy (not symlinks — drift risk lower)

### Known limitations
- Gemini daily quota can be exhausted — multi-ask should accept `-p` to exclude
- No retry on provider failure (intentional — fail-soft is the contract)
- Synthesis prompt is hardcoded — no config file (intentional for v0.x; can templatize at v0.5+)
- No PowerShell wrapper — bash-only (matches Clay's existing `~/.claude/scripts/` convention)

[0.1.0]: 2026-05-22
