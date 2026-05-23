# Multi-Provider Decision Matrix

> **Purpose:** Auto-routing guide for CC. Tells CC when to OFFER a multi-provider fan vs work solo. Lives in CLAUDE.md once Clay greenlights — this file is the project canonical draft.
>
> **Default vocabulary** (3-tier — resolves the "Ask before acting" tension):
> - **Solo** — handle directly with Claude alone
> - **Offer fan-out** — surface the multi-provider option as a recommendation, ask Clay before invoking
> - **Fan-out only on explicit request** — never auto-offer; only if Clay names the wrapper or asks for multi-provider explicitly
>
> Defaults below set the *recommendation*. Actual invocation always asks Clay first (per Behavioral Rule 5).

## Pre-routing checks (run BEFORE table lookup)

1. **Memory first.** Query Hindsight/Engram/Honcho for relevant prior context. If memory answers the question (or answers most of it), fan-out is rarely necessary.
2. **Local evidence first.** If the question can be answered by reading a file, running a command, or checking a log in this session, do that first. First-hand observation > cross-provider synthesis.
3. **Sensitivity classification.** If task involves real credentials/API keys/OAuth tokens, customer PII Clay is processing on others' behalf, Grandpa-specific diagnostic PHI (actual medical records — NOT general Gramophone-project framing), or content Clay explicitly flagged as "local-only" / "don't send to cloud" → jump to **Sovereignty rule** below. For all other work, default to best-available model (cloud routing is acceptable by default; recalibrated 2026-05-23).
4. **Already-fanned check.** If a multi-ask run with relevant scope completed in the last few exchanges, extend that synthesis rather than re-fan.

## Quick decision table

| Task pattern | Trigger phrases / signals | Default | Notes |
|---|---|---|---|
| **Current-facts research** (libraries, APIs, ecosystem state) | "research X", "what's the best for Y", "what's the current best", "what's the SOTA for Y", "did Z change recently", post-training-cutoff claim, library w/ major release ≤18mo | Offer fan-out → `multi-research` (new info) OR `multi-freshness-check` (verifying existing claim) | Exclude local repo version checks (read `package.json`, `pyproject.toml` first) |
| **Prior-art discovery** | "is there a library for X", "should I build or buy Z", before any new subsystem / external dep / durable abstraction | Offer fan-out → `multi-prior-art` | NOT for 20-line helpers; threshold = new subsystem or external dep |
| **Architectural decision lock / decide-between** | "Should I use X or Y", "X vs Y", "which is better X or Y", "between X and Y", "let's go with", "lock this", "commit to", "standardize on", "make this canonical", "final call" | Offer fan-out → `multi-decide` (subject to Stakes calibration heuristic #4) | Solo + Engram lookup if design already constrained by prior ADR; Solo for routine clear-best-answer choices |
| **Adversarial pre-mortem** | Shipping / deployment / release / data-loss / security / blast-radius language; high-cost or irreversible work | Offer fan-out → `multi-falsify` | NOT "this should work" said during debugging — too noisy |
| **Pre-commit code review** | Staged diff with: cross-module changes, public API, auth/data/storage, migration, tests-absent, release branch | Offer fan-out → `multi-diff-review` | Solo review fine for small intra-file diffs |
| **Open exploration / brainstorm** | "let's brainstorm X", "what are my options for", "I need ideas for", "let's explore", "thinking through X", solution-space surveying without decision | Offer fan-out → `multi-brainstorm` (which itself composes `superpowers:brainstorming` first, then fans for divergent options) | Skip if Clay is in tight iteration loop |
| **Reverse-engineering / niche toolchain** (QuibbleRace AS3, Skyrim Papyrus, Flash decompilation, KMP audio quirks) | Domain-specific RE work | Offer fan-out → `multi-research` w/ explicit citation requirement | Cross-model hallucination risk is elevated; require artifacts/repos, not just consensus |
| **Plan / PRD / spec critique** | About to execute a multi-task plan; irreversible scope | Offer fan-out → `multi-falsify` on the plan | Only for plans with high blast-radius; skip for routine TODO lists |
| **Dependency upgrade / migration** | "upgrade X to Y", "migrate from A to B", lockfile changes affecting many files | Offer fan-out → `multi-research` (compatibility / breaking changes), then solo for the implementation | Two-step: research first, build solo |
| **Performance / profiling** | "this is slow", "profile X", interpreting trace output, perf claim | Solo for routine reads → Offer `multi-falsify` on the perf claim if it gates a decision | Don't fan on every flame graph |
| **Test-failure / CI triage** | Red CI, flaky test, deterministic-vs-not unclear | Solo first (gather evidence) → fan only if nondeterministic / cross-platform | Local diagnosis beats cross-provider speculation |
| **Bug fixes / debugging in-context** | Routine fix in code CC already understands | Solo | Local-context heavy; no cross-provider value |
| **Stuck debugging escalation** | "I'm stuck on X", "tried everything for Y", "can't figure out Z", 3+ debug cycles without convergence, heisenbug behavior | Solo via `superpowers:systematic-debugging` FIRST → ESCALATE to `multi-debug` only if hypotheses exhaust | Anti-pattern: do NOT use `multi-debug` on first-cycle debug prompts; it's escalation-only |
| **Code generation in established patterns** | Tests, boilerplate, refactors, scaffolding | Solo | Mechanical work |
| **Writing prose / docs / commit messages** | Any prose output | Solo | Stylistic consistency > multi-perspective |
| **File operations / scripting / build commands** | Deterministic shell-level work | Solo | No model-quality dimension |

## Sovereignty rule (NOT overridable)

Highly sensitive content — real credentials/API keys/OAuth tokens (operational secret leak risk), customer PII Clay is processing on others' behalf (compliance), Grandpa-specific diagnostic PHI (actual medical records, NOT general Gramophone-project framing or music-therapy literature), anything Clay explicitly flags as "local-only" / "don't send to cloud":

- **Cloud fan-out forbidden** (claude, gemini, codex via cloud APIs).
- **Ollama-only** for any model work that's needed. `multi-ask.sh -p ollama` is acceptable but check the next bullet.
- **Logging caveat:** `~/agent/logs/multi-ask.log` and provider-specific logs capture prompt content. For truly sensitive content, prefer **direct ollama API call** (no log path) OR explicitly clear/redact the multi-ask log entry after the run.
- **Synthesis exception:** when ollama-only is required, synthesis is via ollama or skipped entirely. Do NOT route the synthesis step to claude even if the per-provider responses are ollama-sourced.

## Override heuristics (apply when context demands deviation from defaults)

1. **Constraint override.** If Clay signals latency intolerance ("quick check", "mid-flow", "fast answer"), rapid consecutive prompts (<10 words each), in-loop after recent edits, OR a hard token budget concern — drop to Solo regardless of table default. Mention the staleness/depth tradeoff in the answer.
2. **Explicit-route override.** If Clay names a specific skill ("use multi-decide for this"), invoke directly without re-offering. If Clay says "don't fan out" or "solo answer", honor and remember for this thread.
3. **Project-instruction precedence.** Per-project `AGENTS.md` / `CLAUDE.md` / project-specific routing rules override this global matrix. Compliance/privacy rules in particular always win.
4. **Stakes calibration.** Applies to decision-shaped questions ("Should I X or Y", "X vs Y", "which is better", "between X and Y"). Only OFFER fan-out when (a) the choice is irreversible, (b) it affects persistent state (schema, distribution, security), (c) it has high blast radius, OR (d) competing options are well-matched (no clear winner in context). For routine choices with a clear best answer, default to Solo + brief rationale and mention the relevant `multi-*` skill only as a "fyi if you want a deeper survey" footnote — don't make the offer the headline.

## Store-after policy (what to persist where)

When a multi-provider run produces a durable artifact:

| Artifact type | Persist to | When |
|---|---|---|
| `multi-decide` ADR + dissent block | Engram (the wrapper emits a ready-to-copy `<engram-save>` block — OFFER to save, don't auto-save) | After Clay confirms the decision |
| `multi-falsify` failure-mode rankings | Engram (architecture/risk topic) if the decision proceeds | After Clay weighs the risks |
| `multi-research` / `multi-prior-art` findings | Hindsight (default semantic memory) if Clay says "remember this" or the finding is load-bearing | On explicit request only |
| `multi-diff-review` LGTM outputs | Not persisted (ephemeral) | — |
| Sensitive synthesis outputs | NEVER PERSIST to cloud-backed memory. Hindsight is local; check Hindsight's cloud-sync status before persisting. Engram is local. | — |

## Composition patterns (superpowers + multi-ask)

Some superpowers skills compose cleanly with multi-ask wrappers. Not every superpowers skill benefits from a wrapper — most don't. The composition guidance below captures the value cases:

| Pattern | Use |
|---|---|
| `superpowers:brainstorming` → `multi-brainstorm` | `multi-brainstorm` invokes `superpowers:brainstorming` first internally to clarify intent + requirements, then fans the clarified problem to providers for divergent options. Use `multi-brainstorm` directly when multi-provider option spread is the goal. |
| `superpowers:systematic-debugging` → `multi-debug` | `superpowers:systematic-debugging` is the local hypothesis-tree method; `multi-debug` is escalation when local hypotheses exhaust. NOT a first-cycle tool. After `multi-debug` returns hypotheses, RESUME systematic-debugging with the new evidence. |
| `superpowers:writing-plans` → `multi-falsify` | After `superpowers:writing-plans` produces a plan, fan it to `multi-falsify` for adversarial pre-mortem. No separate wrapper needed — `multi-falsify` is the composition target. |
| `superpowers:requesting-code-review` → `multi-diff-review` | When multi-provider review is the goal, use `multi-diff-review` directly instead of `superpowers:requesting-code-review`. They're competing approaches, not stackable. |

Skills with NO multi-provider value (do NOT wrap):
- `superpowers:test-driven-development` — local + deterministic
- `superpowers:receiving-code-review` — process, not analysis
- `superpowers:subagent-driven-development` — SDD already dispatches multi-agent; orthogonal
- `superpowers:finishing-a-development-branch` — process (commit/PR/merge)
- `superpowers:using-git-worktrees` — process tool
- `superpowers:verification-before-completion` — process tool

## Authority and integration

- **Lives in CLAUDE.md** (after `## Multi-Model Routing`, before `## Self-Improvement Cycle`).
- **Additive** to existing Memory System Routing (Hindsight/Engram/Honcho) — pre-routing check #1 enforces memory-first.
- **Codex availability:** This matrix references `codex` (OpenAI ChatGPT Pro OAuth) which is not currently listed in the existing Multi-Model Routing section. The codex wrapper script is `~/.claude/scripts/ask-codex.sh` (Phase 0). When patching CLAUDE.md, ALSO add a one-line addition to the Multi-Model Routing section noting codex as available via multi-ask.sh.
- **Compatibility with Behavioral Rule 5 ("Ask before acting"):** The 3-tier default vocabulary (Solo / Offer fan-out / Fan-out only on explicit request) resolves the tension. "Offer fan-out" means recommend + ask, never auto-invoke.
- **No octo dependency:** This matrix does not reference any `/octo:*` skills (per the Phase 4 octo deprecation). `superpowers:brainstorming` is referenced in the Open Exploration row — verify it remains available before relying on it.
- **Operational details** (failure exit codes, raw-vs-wrapper selection) live in `multi-ask.sh -h` and each wrapper's `SKILL.md`, NOT here. This matrix is routing policy only.
