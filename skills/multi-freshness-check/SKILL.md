---
name: multi-freshness-check
description: Stale-knowledge probe — fan the SAME question to providers with different freshness profiles (web-grounded gemini + training-cutoff claude + training-cutoff codex). Divergence between web and training-data providers flags stale-knowledge risk. Synthesis identifies which claims are likely outdated and which web-confirmed. Use when Clay needs to confirm whether a known answer is still current, especially for API behavior, library versions, framework changes, regulatory facts. Triggers on "is X still true", "has Y changed since [date]", "confirm this fact", "freshness check this", or as a sanity pass before relying on a training-data answer.
---

# multi:freshness-check — Stale-knowledge divergence probe

## When to use this skill

- A claim from training data needs validation against current reality (e.g., "is the Stremio addon API still using v3.7?", "is qwen3:14b still the largest qwen3 that runs on 8GB VRAM?")
- Before relying on a model-provided answer for time-sensitive technical work
- After `multi:research` if any claim was flagged STALENESS RISK
- NOT for: open-ended research (use `multi:research`), opinion-shaped questions (freshness doesn't help)

This skill is the synthesizer's addition from Phase 1 self-validation. Direct fit for Clay's "freshness over training data" preference.

## Fan pattern

Providers: **gemini + claude + codex** (3-way). Each has a different freshness profile:
- **gemini**: web-grounded, real-time (when available)
- **claude**: training cutoff Jan 2026 (for Opus 4.7), reasoning-strong
- **codex**: training cutoff late 2025, code-search-biased

If gemini quota exhausted, this skill is DEGRADED — claude and codex have similar cutoffs, so divergence is less meaningful. Flag this in output. Consider deferring the check.

## Synthesis instructions

```
Synthesize a freshness-divergence check across providers with different freshness profiles.

INPUT: claude (training cutoff Jan 2026, reasoning), gemini (web-grounded real-time), codex (training cutoff late 2025, code-search bias).

1. CONVERGENCE: Where do ALL providers agree? Mark as HIGH FRESHNESS CONFIDENCE.
2. DIVERGENCE ⚠: Where do providers disagree? Specifically: when web-grounded gemini differs from training-cutoff claude/codex, flag as STALE-KNOWLEDGE RISK with web side as likely-correct.
3. DATES/VERSIONS: Pull all explicit dates, version numbers, URLs from each provider's response. Rank by recency.
4. RECOMMENDATION: For each divergence, identify the most likely correct answer + 1-line rationale.

GEMINI-UNAVAILABLE MODE: If only training-data providers responded (no gemini), output a SINGLE BLOCK: "⚠ DEGRADED FRESHNESS CHECK — gemini unavailable. Both responding providers share training-data limitations." Then synthesize convergence/divergence as best-effort and recommend re-running when gemini is available.

Be terse. No preamble. Markdown headers.
```

## Invocation pattern

```bash
echo "<FACT-OR-CLAIM TO VALIDATE>" > /tmp/multi-freshness-prompt.txt

cat > /tmp/multi-freshness-synth.txt <<'EOF'
Synthesize a freshness-divergence check across providers with different freshness profiles.
... (full block above) ...
EOF

bash ~/.claude/scripts/multi-ask.sh \
    -p claude,gemini,codex \
    -s \
    -P /tmp/multi-freshness-synth.txt \
    -t 180 \
    -f /tmp/multi-freshness-prompt.txt
```

## Output shape

Lead with CONVERGENCE (the trustworthy facts). Then DIVERGENCE table with likely-correct flag per row. Then RECOMMENDATION (one line). Synthesis run ID at bottom.

If degraded mode triggered: surface the degradation banner prominently.

## Exit code handling

Same as `multi:research`. If exit=3 with only claude+codex succeeded (gemini failed), trigger degraded mode in output presentation.
