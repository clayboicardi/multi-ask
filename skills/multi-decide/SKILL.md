---
name: multi-decide
description: Lock an architectural decision with multi-provider consensus. Fans the decision question to claude (tradeoffs) + gemini (current-state context) + codex (implementation risk); synthesis emits an ADR-shaped artifact with dissent preserved and a ready-to-paste engram-save block. Use when Clay needs to transition from research/debate to a committed baseline (matches his Strategic Decision-Locker + Immutable Decision Auditor traits). Triggers on "decide between X and Y", "lock this decision", "I need to commit to an architecture for Z", "what's the right call here".
---

# multi:decide — Architectural decision locking

## When to use this skill

- Clay needs to commit to a specific architecture / library / pattern and move on
- Hard tech choices where post-hoc audit trail matters (matches Clay's Immutable Decision Auditor trait)
- After research/discovery has surfaced the options — this skill converges, not explores
- NOT for: open exploration (use `multi:research` or `multi:prior-art`), high-uncertainty proposals (use `multi:falsify` first to stress-test)

## Fan pattern

Providers: **claude + gemini + codex** (3-way). Ollama excluded per Phase 1 self-validation finding ("ollama produced weak reasoning, nothing load-bearing on high-stakes decisions").

If gemini quota exhausted, fall back to `-p claude,codex`.

## Synthesis instructions

```
Synthesize a locked architectural decision from multiple providers.

Output an ADR-shaped artifact:

# Decision: <short title>

## Context
Plain statement of the problem and constraints. Facts only. No speculation.

## Decision
The chosen path. One sentence.

## Rationale
2-3 bullets. Why this over the alternatives.

## Consequences
- POSITIVE: trade-offs gained
- NEGATIVE: trade-offs accepted

## Dissent ⚠
Provider positions that disagreed with the consensus. Preserve verbatim summary per provider. DO NOT paper over.

## Engram save block
A ready-to-copy block in this exact format:

```engram-save
topic: architecture/<short-slug>
type: decision
content: |
  <2-4 sentence decision summary>
  
  Rationale: <one line>
  
  Dissent (preserved): <one line per dissenting provider, or "none">
```

ESCALATION GUARD: If providers fundamentally disagree (no clear majority OR all three positions mutually incompatible), DO NOT force a decision. Output instead:

# NO CONSENSUS — escalate to Clay

Then list each provider's position verbatim. Recommend Clay either (a) reframe the question or (b) make the call manually with full information.

Be terse. No preamble.
```

## Invocation pattern

```bash
echo "<DECISION QUESTION + relevant context>" > /tmp/multi-decide-prompt.txt

cat > /tmp/multi-decide-synth.txt <<'EOF'
Synthesize a locked architectural decision from multiple providers.
... (full block above) ...
EOF

bash ~/.claude/scripts/multi-ask.sh \
    -p claude,gemini,codex \
    -s \
    -P /tmp/multi-decide-synth.txt \
    -t 300 \
    -f /tmp/multi-decide-prompt.txt
```

## Output shape

Present the ADR verbatim. If Clay confirms the decision, OFFER to commit the engram-save block via `mcp__plugin_engram_engram__mem_save` — don't auto-commit. If the escalation guard triggered, present positions and stop.

## Exit code handling

Same as `multi:research`.
