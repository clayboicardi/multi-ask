---
name: multi-debug
description: Multi-provider escalation for STUCK debugging — composes superpowers:systematic-debugging first, then fans the stuck-case description (symptoms + hypotheses tried + evidence gathered + ruled-out + uncertain) to claude+codex+ollama for fresh hypothesis generation. ESCALATION ONLY — not for default debug prompts. Use AFTER local systematic debugging has exhausted hypotheses and the root cause is still unclear. Triggers when Clay says "I'm stuck on X", "tried everything for Y", "can't figure out Z", or when CC has cycled through 3+ hypotheses without convergence.
---

# multi:debug — Multi-provider stuck-case debugging escalation

## When to use this skill

**ESCALATION ONLY. NOT for routine debugging.**

Use AFTER `superpowers:systematic-debugging` has:
1. Built a hypothesis tree for the bug
2. Tested leading hypotheses against local evidence
3. Either falsified all leading hypotheses OR found contradictory evidence

Specifically when:
- Clay says "I'm stuck on X", "tried everything for Y", "can't figure out Z", "I've been at this for hours"
- Multiple debug cycles have produced contradictory or insufficient evidence
- The bug exhibits cross-platform / nondeterministic / heisenbug behavior
- You (CC) recognize you've cycled through 3+ hypotheses without convergence in a single debugging session

DO NOT trigger on:
- First-cycle debug prompts ("there's a bug here", "fix this error")
- Bug reports with clear local evidence available (run the test, read the log, check the diff)
- Routine fixes — the Decision Matrix's "Bug fixes / debugging in-context" row says **Solo**, and that remains correct

## Workflow (compose with superpowers:systematic-debugging first)

**Step 1 — Run systematic-debugging locally.** Invoke `superpowers:systematic-debugging` for the hypothesis-tree method. Gather evidence, test hypotheses, document what's been tried and what failed. This MUST happen first.

**Step 2 — Recognize when you're stuck.** Signals: leading hypotheses falsified, no obvious next test, evidence is contradictory, you're cycling without convergence. At that point, escalate.

**Step 3 — Construct the stuck-case description.** This is the input that goes to providers. It must include:
- **Symptoms** (what's broken + reproduction steps + when it started failing if known)
- **Hypotheses tried** (each one + why it was falsified)
- **Evidence gathered** (relevant logs, test outputs, observations)
- **What's been ruled out** (eliminated possibilities and how)
- **What remains uncertain** (the gaps in your understanding)

**Step 4 — Fan to providers.** Pass the stuck-case description to claude+codex+ollama. The synthesis ranks fresh hypotheses by likelihood × testability and suggests the smallest next diagnostic command for the top candidates.

**Step 5 — Return to systematic-debugging.** After the fan returns, integrate the new hypotheses into the local hypothesis tree and continue with `superpowers:systematic-debugging`. `/multi:debug` is one-shot escalation, not a continuous tool.

## Fan pattern

Providers: **claude + codex + ollama** (3-way). NO gemini — debugging value is in code/logic reasoning, not web context. Web search rarely solves novel bugs.

- **claude**: reasoning-strong, generates structured hypothesis trees
- **codex**: code-search-biased, may recognize similar bug patterns from training data
- **ollama**: contrarian-simple framings, sometimes asks "did you check the obvious thing" — useful counterweight to overthinking

## Synthesis instructions (write to tmpfile, pass via -P)

```
Synthesize multi-provider hypotheses for a stuck debugging case.

INPUT: Each provider was given the same stuck-case description (symptoms + tried hypotheses + evidence + what's ruled out + what's uncertain). Their task was to propose NEW hypotheses not already in the "tried" list.

1. FRESH HYPOTHESES: List each distinct hypothesis providers proposed that wasn't already in the "tried" list. Deduplicate by underlying cause, not by wording.
2. RANK by LIKELIHOOD × TESTABILITY: Sort by (a) how likely this is the root cause given the evidence, (b) how cheap it is to test. Cheap-to-test high-likelihood hypotheses go to the top.
3. SMALLEST NEXT DIAGNOSTIC: For the top 3, suggest the smallest command/test/print/log that would distinguish this hypothesis from the alternatives. Be CONCRETE (e.g., "add `print(repr(x))` at line 42 and rerun" — NOT "investigate variable X").
4. PROVIDERS THAT AGREED: If 2+ providers converged on the same hypothesis, mark with ⭐ (higher confidence — multi-source agreement on a fresh hypothesis is meaningful).
5. CONTRARIAN-SIMPLE CHECK: Did ollama or any provider ask if the obvious thing was checked? Surface those explicitly even if they seem trivial. Heisenbugs often hide behind "did you actually check that".

Be terse. No preamble. NO REASSURANCE. Hypothesis-and-test-only.
```

## Invocation pattern

```bash
# After systematic-debugging stalls, construct stuck-case file:
cat > /tmp/multi-debug-prompt.txt <<'EOF'
STUCK CASE — debugging escalation.

SYMPTOMS:
<what's broken + reproduction steps + when it started failing>

HYPOTHESES TRIED (and falsified):
1. <hypothesis> — falsified by <evidence>
2. ...

EVIDENCE GATHERED:
<logs, test outputs, observations>

WHAT'S RULED OUT:
<eliminated possibilities and how>

WHAT REMAINS UNCERTAIN:
<the gaps>

YOUR TASK: Propose NEW hypotheses we haven't tried. For each, suggest the smallest diagnostic command/test/print to distinguish it from the alternatives.
EOF

cat > /tmp/multi-debug-synth.txt <<'EOF'
Synthesize multi-provider hypotheses for a stuck debugging case.
... (full block above) ...
EOF

bash ~/.claude/scripts/multi-ask.sh \
    -p claude,codex,ollama \
    -s \
    -P /tmp/multi-debug-synth.txt \
    -t 240 \
    -f /tmp/multi-debug-prompt.txt
```

## Output shape

Lead with the top 3 ranked hypotheses + their smallest-next-diagnostic for each. Then full list of remaining hypotheses (less detail). Then contrarian-simple checks if any (with explicit "yes you should actually verify this").

Recommend Clay run the top diagnostic and report back. When new evidence arrives, return to `superpowers:systematic-debugging` with the updated hypothesis tree.

## ⚠ Anti-pattern guard

If you (CC) find yourself invoking `/multi:debug` on a routine bug, **stop and re-read the "When to use this skill" section above**. The Decision Matrix's "Bug fixes / debugging in-context" row says Solo — that remains correct for the common case. `/multi:debug` is a tool for when local methods have genuinely stalled, not a faster way to get hypotheses.

Cargo-cult risk: invoking `/multi:debug` because multi-provider feels thorough. Don't. The cost is real (latency, tokens, attention) and the value comes from being actually stuck.

## Exit code handling

Same as `/multi:research`. Note: if exit=3 (partial fan) and only ollama or only one cloud provider responded, output quality degrades significantly — debugging needs the reasoning capacity. Consider rerunning when more providers are available.
