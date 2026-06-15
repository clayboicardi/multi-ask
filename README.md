# multi-ask

Multi-provider AI orchestration shim for Claude Code. Replaces octo's failed orchestration layer with a thin direct-CLI fan-out + Claude-synthesized output.

## Why this exists

Octo (`@nyldn-plugins/octo`) was meant to be the multi-provider orchestration layer for Claude Code — fan a prompt to claude/gemini/codex/ollama in parallel, synthesize the results. In practice it had chronic reliability failures: round-1 timeouts at 480s, jq parse errors, missing state caches, plugin cache drift. Multiple upstream PRs filed (#408, #410, #414) without resolving the underlying pipeline issues.

Empirical finding: the providers themselves work fine via headless CLIs. Octo's middleware was the bottleneck.

`multi-ask` is the replacement: thin bash wrappers around each provider's headless CLI, plus a fan-out orchestrator that uses background processes + tempfile collection. No state files. No jq pipelines. No orchestration framework. ~25 second 4-provider fan-out + Claude-synthesized output.

## What it does

```bash
# Fan to 3 providers, synthesize via claude-opus-4-8[1m]
multi-ask.sh -p claude,codex,ollama -s "Your prompt"

# Pin specific models per provider
multi-ask.sh -p claude:claude-sonnet-4-6,ollama:qwen3:8b -s "Quick check"

# Full 4-way (when Gemini quota available)
multi-ask.sh -s "Architecture question"
```

Each provider runs in parallel. Outputs collect to a tempdir. Optional synthesis pass via `claude -p` produces unified output with explicit consensus / disagreement markers.

## Status

| Phase | Description | Status |
|---|---|---|
| 0 | Provider wrappers + multi-ask orchestrator | ✅ Shipped 2026-05-22 |
| 1 | `/multi:*` slash-command wrapper skills | ✅ Shipped 2026-05-22 (6 skills: research, prior-art, decide, falsify, diff-review, freshness-check) |
| 2 | CLAUDE.md Decision Matrix for auto-routing | ✅ Shipped 2026-05-23 (15-row matrix + 3-tier defaults + stakes calibration) |
| 3 | Superpowers integration patterns | ✅ Shipped 2026-05-23 (2 new wrappers: multi-brainstorm, multi-debug + composition notes) |
| 4 | Uninstall octo + custom doctor skill | ✅ Shipped 2026-05-23 (multi-doctor 6-category diagnostics + octo plugin disabled + 5 project/identity files patched) |

All four phases shipped. **9** `/multi:*` wrapper skills are deployed: `multi-research`, `multi-prior-art`, `multi-decide`, `multi-falsify`, `multi-diff-review`, `multi-freshness-check`, `multi-brainstorm`, `multi-debug`, `multi-doctor`.

## Installation

Runtime files deploy to `~/.claude/scripts/` (CC's expected location):

```bash
bash install.sh
```

This copies `scripts/*.sh` from this project to `~/.claude/scripts/` and sets executable bits.

To uninstall (restores backups if any):
```bash
bash uninstall.sh
```

## Architecture

See [ARCHITECTURE.md](ARCHITECTURE.md) for design rationale, provider-specific gotchas, and the sync pattern between this project and the deployed runtime.

## Requirements

- `claude` CLI (Claude Code, OAuth via Pro/Max subscription)
- `codex` CLI (OpenAI ChatGPT Pro subscription, OAuth via `~/.codex/auth.json`)
- `gemini` CLI (Google AI Studio OAuth). Note: the standalone `gemini` CLI is being retired for consumer tiers around mid-2026 (≈2026-06-18) in favor of the Antigravity CLI (`agy`); if you depend on Gemini, plan to point `ask-gemini.sh` at `agy`.
- `ollama` (local — for privacy fallback / 4th perspective)
- `CEREBRAS_API_KEY` env var (optional — only for the opt-in `cerebras` provider; calls the Cerebras HTTP API via `curl` + `jq`)
- `jq` (for ollama + cerebras HTTP API response parsing)
- `curl`, `timeout`, `bash` 4+ (standard on Git Bash + macOS/Linux)

## Configuration

Environment variables (set in `~/.claude/settings.json` env block or shell rc):

| Variable | Purpose | Default |
|---|---|---|
| `CODEX_MODEL` | Codex model pin (legacy alias: `OCTOPUS_CODEX_MODEL`) | `gpt-5.5` |
| `CLAUDE_SYNTHESIS_MODEL` | Claude model for synthesis | `claude-opus-4-8[1m]` |
| `CLAUDE_FALLBACK_MODEL` | Auto-fallback if primary overloaded | `claude-sonnet-4-6` |
| `OLLAMA_MODEL` | Default local model | `qwen3:14b` |
| `GEMINI_MODEL` | Gemini default model | (whatever `gemini` CLI defaults to) |
| `CEREBRAS_API_KEY` | Cerebras API key (required only for the opt-in `cerebras` provider) | (none) |
| `CEREBRAS_MODEL` | Cerebras default model | `zai-glm-4.7` |
| `MULTI_ASK_PROVIDERS` | Default provider set | `claude,gemini,codex` |

Model pin docs (quarterly review):
- [Claude synthesis pin](docs/claude-synthesis-model-pin.md) — next review 2026-08-20
- Codex pin: `~/agent/codex-model-pin.md` — next review 2026-08-20

## License

MIT (matching clayworks-lite). See LICENSE.

## Author

Clay Haworth, 2026-05-22.
