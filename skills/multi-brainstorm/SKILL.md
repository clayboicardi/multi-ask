---
name: multi-brainstorm
description: Multi-provider brainstorming — composes superpowers:brainstorming for intent clarification, then fans the clarified problem to claude+gemini+codex for divergent option generation, then synthesizes a ranked distinct-option list. Use when Clay wants a wide solution space for an open-ended problem and single-model brainstorming would converge too fast. Distinct from /multi:research (facts), /multi:prior-art (existing solutions), and /multi:decide (locking a known choice) — this is theoretical-option generation. Triggers on "let's brainstorm X", "what are my options for Y", "I need ideas for Z", or when CC's solo answer would feel constrained by single-model bias.
---

# multi:brainstorm — Multi-provider divergent option generation

## When to use this skill

- Open-ended problem where multiple viable approaches exist and the solution space hasn't been narrowed
- Triggers: "let's brainstorm X", "what are my options for Y", "I need ideas for Z"
- Solution-space surveying BEFORE narrowing to a specific path or committing to a direction
- NOT for: current-facts research (use `/multi:research`), prior-art / existing-library discovery (use `/multi:prior-art`), architectural decision lock when alternatives are already known (use `/multi:decide`), or stuck debugging (use `/multi:debug` after `superpowers:systematic-debugging` stalls)

## Workflow (compose with superpowers:brainstorming first)

**Step 1 — Clarify intent.** Invoke `superpowers:brainstorming` FIRST. That skill clarifies user intent and requirements before any ideation begins. Skipping this step risks fanning the wrong problem shape to providers and getting irrelevant options.

**Step 2 — Fan with the clarified problem.** Once `superpowers:brainstorming` has produced a refined problem statement (and any initial direction tendencies Clay endorsed), pass THAT to multi-ask.sh — not the original raw question.

**Step 3 — Synthesize for divergence.** Use a `-P` custom synthesis instructions file that EXPLICITLY optimizes for divergence, not consensus. Multi-ask.sh's default synthesis emphasizes consensus, which is the wrong frame for brainstorming.

## Fan pattern

Providers: **claude + gemini + codex** (3-way). Each provider brings a different lens:
- **claude**: reasoning-strong, generates structured option trees
- **gemini**: web-aware, may surface real-world examples and current-practice options
- **codex**: code-search-biased, recognizes similar patterns from large codebases

If gemini quota exhausted, fall back to `-p claude,codex,ollama` (ollama adds contrarian-simple framings — useful for catching obvious options the smarter models overthink past).

## Synthesis instructions (write to tmpfile, pass via -P)

```
Synthesize a multi-provider brainstorming session into a ranked distinct-option list.

CRITICAL: Optimize for DIVERGENCE, not consensus. Distinct viable options > unified position. If providers converged on the same option, that's a baseline floor — but the body of output is the spread.

1. DISTINCT OPTIONS: List each unique approach by name. Group near-duplicates into single options with a note. Aim for 5-10 distinct options total across providers.
2. PROS/CONS: One line each per option. Be terse.
3. RANK by FIT: For each option, estimate fit to the user's stated constraints (or general fit if constraints weren't stated). Top of list = best fit.
4. NOVEL ANGLES: Did any single provider raise an approach the others missed? Flag with ⭐ — these are higher-novelty options worth attention, even if low-confidence.
5. CONSENSUS FLOOR: If multiple providers converged on 1-2 options, note that as a "baseline consensus" at the bottom — but the body of output is divergent options.

Be terse. No preamble. Markdown headers. NO REASSURANCE — just options and their tradeoffs.
```

## Invocation pattern

```bash
# After superpowers:brainstorming has clarified the problem:
CLARIFIED_PROBLEM="<refined problem statement from brainstorming, with any stated constraints>"
echo "$CLARIFIED_PROBLEM" > /tmp/multi-brainstorm-prompt.txt

cat > /tmp/multi-brainstorm-synth.txt <<'EOF'
Synthesize a multi-provider brainstorming session into a ranked distinct-option list.
... (full block above) ...
EOF

bash ~/.claude/scripts/multi-ask.sh \
    -p claude,gemini,codex \
    -s \
    -P /tmp/multi-brainstorm-synth.txt \
    -t 240 \
    -f /tmp/multi-brainstorm-prompt.txt
```

## Output shape

Lead with the top 3-5 most-fit options (one-line pros/cons each). Then list NOVEL ANGLES (⭐) if any. Then list remaining options in rank order. Note the consensus floor at the bottom if multiple providers converged.

After presenting, recommend Clay either:
- (a) pick a direction to narrow further
- (b) escalate top contenders to `/multi:decide` for ADR-shaped commitment
- (c) escalate top contenders to `/multi:falsify` for adversarial pre-mortem

## Exit code handling

Same as `/multi:research`. Note: with divergence-optimized synthesis, exit=3 (partial fan) still produces useful output as long as ≥2 providers responded — the option spread holds.
