---
name: multi-falsify
description: Adversarial pre-mortem — what breaks if we ship X? Fans the proposal to claude + gemini + codex with explicit instructions to ATTACK not validate. Synthesis suppresses consensus and ranks failure modes by likelihood × blast radius. Use BEFORE committing to a decision when stakes are high. Maps to Clay's Quantitative Falsification trait (requires statistical/risk validation to transition from proposal to action). Triggers on "what could go wrong with X", "stress-test this design", "find failure modes", "pre-mortem this", "convince me NOT to build this".
---

# multi:falsify — Adversarial pre-mortem

## When to use this skill

- BEFORE locking a decision via `multi:decide` (use falsify to surface risks first)
- After a design proposal that "feels right" — does it survive adversarial probing?
- High-stakes architecture choices for Kiln/Maestro/Clayworks where post-hoc course-correction is expensive
- NOT for: code review (use `multi:diff-review`), research (use `multi:research`)

This skill is NOVEL — no octo equivalent. It exists because raw multi-ask.sh defaults to consensus-bias synthesis, which is the wrong frame for risk discovery.

## Fan pattern

Providers: **claude + gemini + codex** (3-way). Each prompted to ATTACK the proposal.

## Critical: Per-provider attack framing

Unlike other wrappers, this skill PREPENDS an adversarial instruction to the user's proposal BEFORE sending to providers:

```
ADVERSARIAL FRAMING — your task is to ATTACK the proposal below, NOT validate it.

Find every plausible failure mode. Find every constraint the author missed. Find every operational risk.

DO NOT include reassurance. DO NOT say "this is reasonable but...". DO NOT offer alternatives — only failure modes.

PROPOSAL TO ATTACK:
<user's proposal>
```

## Synthesis instructions

```
Synthesize an adversarial pre-mortem from multiple providers.

CRITICAL: SUPPRESS CONSENSUS AND AGREEMENT. The goal is failure modes, not validation. If providers agree the proposal is fine, that itself is a failure mode (groupthink — flag it).

1. FAILURE MODES: List every distinct failure mode any provider raised. Deduplicate by SIMILARITY, not by majority. A failure mode raised by only one provider still counts.
2. RANK: Sort by likelihood × blast radius. Top of list = highest priority risks. Use HIGH/MEDIUM/LOW for each axis.
3. DETECTION: For each failure mode, what early signal would surface it? (log line, metric, user complaint, test fail, monitoring alert)
4. MITIGATION: One-line mitigation per failure mode. If no mitigation exists or it's an inherent constraint, mark "ACCEPT or AVOID-FEATURE".
5. UNANSWERED RISKS: Risks providers raised but couldn't characterize. Flag for human investigation.

Be terse. No preamble. NO REASSURANCE. Adversarial framing throughout.
```

## Invocation pattern

```bash
# Build the attack-framed prompt
PROPOSAL="<user's design proposal>"
cat > /tmp/multi-falsify-prompt.txt <<EOF
ADVERSARIAL FRAMING — your task is to ATTACK the proposal below, NOT validate it.

Find every plausible failure mode. Find every constraint the author missed. Find every operational risk.

DO NOT include reassurance. DO NOT say "this is reasonable but...". DO NOT offer alternatives — only failure modes.

PROPOSAL TO ATTACK:
$PROPOSAL
EOF

cat > /tmp/multi-falsify-synth.txt <<'EOF'
Synthesize an adversarial pre-mortem from multiple providers.
... (full block above) ...
EOF

bash ~/.claude/scripts/multi-ask.sh \
    -p claude,gemini,codex \
    -s \
    -P /tmp/multi-falsify-synth.txt \
    -t 240 \
    -N 3 \
    -f /tmp/multi-falsify-prompt.txt
```

The `-N 3` flag is REQUIRED for this skill: adversarial-mode panel diversity IS the value-add, so quorum=3 ensures synthesis isn't proceeding on a degraded panel. multi-ask.sh refuses synthesis below the threshold (exit 6) unless `-A` is also passed. If a provider fails (OAuth/quota/sandbox), re-run before falling back to `-A` — a 2/3 falsify is structurally weaker than a 3/3 (Tier-0 finding from self-falsify run 20260523T215934Z-2342176).

## Output shape

Lead with the top-3 highest-rank failure modes (severity × likelihood). Then full table. Then UNANSWERED RISKS section if any. Synthesis run ID at bottom.

## Exit code handling

Same as `multi:research`. Additionally:
- **Exit 6** (degraded panel below min-panel-size): re-run before falling back to `-A`. Adversarial-mode diversity loss matters more here than in other wrappers.
- If all providers respond with reassurance/validation despite the adversarial framing, that's a meta-failure — flag explicitly to Clay (providers may be hitting safety training).
- Soft-fail reasons (empty / too-short / refusal-pattern-matched provider responses) surface in the orchestrator's RESULTS log and in the FAILED block of the synthesis input; check these when diagnosing a degraded run.
