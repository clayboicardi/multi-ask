# Phase 1 — Wrapper Skills Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build six `/multi:*` slash-skill wrappers around `multi-ask.sh` that route different workflow stages (research, prior-art, decide, falsify, diff-review, freshness-check) through provider-specific fan-outs with custom synthesis prompts.

**Architecture:** Each wrapper is a `~/Projects/multi-ask/skills/multi-<name>/SKILL.md` documenting trigger conditions, fan pattern, and synthesis-instruction template. To support per-wrapper synthesis instructions without forking `multi-ask.sh`, the orchestrator gains a `-P FILE` flag that replaces the default "YOUR TASK" block in the synthesis prompt. One helper script (`multi-diff-review.sh`) encapsulates git-diff capture + empty-diff guard for the diff-review wrapper. `install.sh` already handles `skills/<name>/` deployment (commit d20fec8) — no install.sh changes required.

**Tech Stack:** bash 4+, multi-ask.sh, ask-claude.sh (for synthesis), claude-opus-4-7 as the synthesis model, markdown SKILL.md files with YAML frontmatter for skill triggering.

---

## File Structure

**Project canonical (`~/Projects/multi-ask/`):**

```
scripts/
  multi-ask.sh                          ← MODIFY: add -P FILE flag
  multi-diff-review.sh                  ← CREATE: helper for diff-review skill
skills/
  multi-research/SKILL.md               ← CREATE
  multi-prior-art/SKILL.md              ← CREATE
  multi-decide/SKILL.md                 ← CREATE
  multi-falsify/SKILL.md                ← CREATE
  multi-diff-review/SKILL.md            ← CREATE
  multi-freshness-check/SKILL.md        ← CREATE
docs/
  plans/2026-05-22-phase1-wrapper-skills.md  ← THIS DOC
README.md                               ← MODIFY: Phase 1 status to ✅
ARCHITECTURE.md                         ← MODIFY: document -P flag + skill set
```

**Runtime (`~/.claude/`, deployed by install.sh):**

```
scripts/
  multi-ask.sh
  multi-diff-review.sh
skills/
  multi-research/SKILL.md
  multi-prior-art/SKILL.md
  multi-decide/SKILL.md
  multi-falsify/SKILL.md
  multi-diff-review/SKILL.md
  multi-freshness-check/SKILL.md
```

**Constraint reminder (gemini quota):** All Phase 1 tests use `-p claude,codex,ollama` explicitly. The default `-p claude,gemini,codex` reintroduces gemini once quota resets.

---

## Task 1: Add `-P FILE` flag to multi-ask.sh

**Files:**
- Modify: `~/Projects/multi-ask/scripts/multi-ask.sh:38-90` (argument parsing) and `:270-303` (synthesis prompt construction)

**Why first:** Tasks 2-7 (the six wrapper skills) each invoke `multi-ask.sh -P <synth-instructions>`. The flag must exist before the wrappers can be tested.

- [ ] **Step 1: Add the synthesis-instructions probe (smoke test scaffolding)**

Create a tmpfile that will hold custom synthesis instructions and pre-populate it with a recognizable marker. We will assert this marker appears in the constructed synthesis-prompt.txt after the run.

Run:
```bash
echo "MARKER-XYZZY-CUSTOM-SYNTH-INSTRUCTIONS" > /tmp/multi-ask-P-test-instructions.txt
echo "what is 2+2?" > /tmp/multi-ask-P-test-prompt.txt
```

- [ ] **Step 2: Verify current behavior does NOT honor a -P flag (baseline)**

Run:
```bash
bash ~/Projects/multi-ask/scripts/multi-ask.sh -P /tmp/multi-ask-P-test-instructions.txt -p ollama -s -t 60 -f /tmp/multi-ask-P-test-prompt.txt 2>&1 | head -5
```

Expected: `ERROR: Unknown option -P` (or similar — confirms `-P` is not yet a recognized flag).

- [ ] **Step 3: Edit getopts string + case branch**

Edit `~/Projects/multi-ask/scripts/multi-ask.sh`:

Replace the `getopts` line at line 78:
```bash
while getopts "p:sS:t:o:qf:h" opt; do
```
with:
```bash
while getopts "p:sS:t:o:qf:P:h" opt; do
```

Add a new variable declaration near the existing argument-parsing block (around line 46, after `PROMPT=""`):
```bash
SYNTH_INSTRUCTIONS_FILE=""
```

Add a new case branch inside the `case $opt in` block (insert after the `f) PROMPT_FILE="$OPTARG" ;;` line at line 86):
```bash
        P) SYNTH_INSTRUCTIONS_FILE="$OPTARG" ;;
```

Update the `usage()` function (line 48-76). Add a new line in the Options block, after the `-f FILE` line (around line 64):
```
  -P FILE      Synthesis-instructions file (overrides default YOUR TASK block).
               Use to customize synthesis output shape per wrapper skill.
```

- [ ] **Step 4: Replace the hardcoded YOUR TASK block when -P given**

Edit the synthesis-prompt construction block (lines 273-303). Locate the block:

```bash
        echo "YOUR TASK:"
        echo "1. Lead with a synthesized answer: the unified position when providers AGREE."
        echo "2. Then DISAGREEMENTS: where do providers diverge? Highlight, don't paper over."
        echo "3. Then UNIQUE INSIGHTS: ideas only one provider raised that look load-bearing."
        echo "4. Then YOUR ADDITION: any perspective the panel missed that you (synthesizer) bring."
        echo ""
        echo "Be terse, structured, no preamble. Markdown headers. Mark disagreements with ⚠."
```

Replace those eight lines with:
```bash
        if [[ -n "$SYNTH_INSTRUCTIONS_FILE" ]] && [[ -f "$SYNTH_INSTRUCTIONS_FILE" ]]; then
            echo "YOUR TASK:"
            cat "$SYNTH_INSTRUCTIONS_FILE"
        else
            echo "YOUR TASK:"
            echo "1. Lead with a synthesized answer: the unified position when providers AGREE."
            echo "2. Then DISAGREEMENTS: where do providers diverge? Highlight, don't paper over."
            echo "3. Then UNIQUE INSIGHTS: ideas only one provider raised that look load-bearing."
            echo "4. Then YOUR ADDITION: any perspective the panel missed that you (synthesizer) bring."
            echo ""
            echo "Be terse, structured, no preamble. Markdown headers. Mark disagreements with ⚠."
        fi
```

Add a validation guard near the prompt-resolution block (after line 117, before output-dir setup):
```bash
if [[ -n "$SYNTH_INSTRUCTIONS_FILE" ]] && [[ ! -f "$SYNTH_INSTRUCTIONS_FILE" ]]; then
    echo "ERROR: Synthesis instructions file not found: $SYNTH_INSTRUCTIONS_FILE" >&2
    exit 1
fi
```

Add a log line near the existing log() calls (after line 134's START log):
```bash
[[ -n "$SYNTH_INSTRUCTIONS_FILE" ]] && log "SYNTH_INSTRUCTIONS_FILE=$SYNTH_INSTRUCTIONS_FILE"
```

- [ ] **Step 5: Run the smoke test against the modified script**

Run:
```bash
bash ~/Projects/multi-ask/scripts/multi-ask.sh -P /tmp/multi-ask-P-test-instructions.txt -p ollama -s -t 60 -f /tmp/multi-ask-P-test-prompt.txt > /tmp/multi-ask-P-test.out 2>&1
echo "exit=$?"
```

Then inspect the synthesis-prompt.txt that multi-ask.sh writes (path will appear in the output's `Output dir:` line):
```bash
OUTDIR=$(grep "^Output dir:" /tmp/multi-ask-P-test.out | awk '{print $3}')
grep "MARKER-XYZZY-CUSTOM-SYNTH-INSTRUCTIONS" "$OUTDIR/synthesis-prompt.txt" && echo "PASS: custom instructions honored"
```

Expected:
- `exit=0`
- `PASS: custom instructions honored`

- [ ] **Step 6: Negative test — bad file path is rejected**

Run:
```bash
bash ~/Projects/multi-ask/scripts/multi-ask.sh -P /tmp/does-not-exist-XYZZY.txt -p ollama -s -t 60 -f /tmp/multi-ask-P-test-prompt.txt 2>&1 | head -3
echo "exit=$?"
```

Expected: `ERROR: Synthesis instructions file not found: /tmp/does-not-exist-XYZZY.txt` and `exit=1`.

- [ ] **Step 7: Negative test — default behavior preserved when -P not given**

Run:
```bash
bash ~/Projects/multi-ask/scripts/multi-ask.sh -p ollama -s -t 60 -f /tmp/multi-ask-P-test-prompt.txt > /tmp/multi-ask-default-test.out 2>&1
OUTDIR=$(grep "^Output dir:" /tmp/multi-ask-default-test.out | awk '{print $3}')
grep "DISAGREEMENTS:" "$OUTDIR/synthesis-prompt.txt" && echo "PASS: default block present"
```

Expected: `PASS: default block present` (confirms backward compatibility).

- [ ] **Step 8: Deploy via install.sh**

Run:
```bash
bash ~/Projects/multi-ask/install.sh
```

Expected output line: `↻ multi-ask.sh (will update)` followed by a backup line.

- [ ] **Step 9: Confirm deployed copy works**

Run:
```bash
~/.claude/scripts/multi-ask.sh -h | grep -- '-P FILE'
```

Expected: the `-P FILE` line appears in the help output of the deployed script.

NOTE: We do NOT commit yet — Task 11 commits the whole phase as one unit.

---

## Tasks 2-7: Build the six wrapper SKILL.md files (parallel-eligible)

These tasks are independent and may be dispatched to parallel subagents (one per skill). Each task creates one SKILL.md and one optional synthesis-instructions reference. After all six are built, Task 8 deploys them together.

### Task 2: Build `/multi:research` skill

**Files:**
- Create: `~/Projects/multi-ask/skills/multi-research/SKILL.md`

- [ ] **Step 1: Create the skill directory and file**

```bash
mkdir -p ~/Projects/multi-ask/skills/multi-research
```

Write the file `~/Projects/multi-ask/skills/multi-research/SKILL.md` with this exact content:

````markdown
---
name: multi-research
description: Multi-source current-facts research. Fan a question to web-grounded gemini + reasoning-strong claude + code-search-biased codex; synthesis enforces citation discipline, dates, version numbers, and "what changed recently" flags. Use for ecosystem/library/API questions where freshness matters more than depth. Triggers on user requests like "research X", "what's the SOTA library for Y", "did the API for Z change recently", or any current-facts query where training-data staleness is a risk.
---

# multi:research — Multi-source current-facts research

## When to use this skill

- User asks "research X", "what's the current state of Y", "what library should I use for Z"
- Ecosystem/library/framework comparisons where versions matter (e.g., Kotlin Multiplatform audio libs for Kiln, Stremio SDK options for Maestro, Flash decompiler options for QuibbleRace)
- Any current-facts query where Claude's training cutoff might be stale
- NOT for: open-ended brainstorming (use `superpowers:brainstorming`), code review (use `multi:diff-review`), pre-build "has anyone solved this" (use `multi:prior-art`)

## Fan pattern

Providers: **claude + gemini + codex** (3-way). Ollama excluded: no web, training cutoff irrelevant for current-facts work.

If gemini quota exhausted, fall back to `-p claude,codex` (note: weaker freshness — flag staleness risk in output).

## Synthesis instructions

Write these to a tmpfile and pass via `-P`:

```
Synthesize current-facts research from multiple providers.

1. SOURCED FACTS: List facts with explicit sources (URLs, dates, version numbers). Group by topic. Mark source as [web], [training-data], or [inferred].
2. INFERENCE: Provider claims without explicit sourcing. Flag as inference. Include reasoning.
3. DISAGREEMENTS: Provider claims that contradict each other. Surface with ⚠ and list all positions.
4. STALENESS RISK: For each non-web-sourced claim, note training cutoff vs claim recency. Flag claims about post-2025 events sourced only from training data.
5. SYNTHESIS: Unified position with confidence level (high/medium/low) per major claim.

Be terse. No preamble. Markdown headers.
```

## Invocation pattern

CC constructs this command for the user's research query:

```bash
# 1. Write the user's research question to a tmpfile
echo "<USER QUESTION HERE>" > /tmp/multi-research-prompt.txt

# 2. Write synthesis instructions to a tmpfile (the block above)
cat <<'EOF' > /tmp/multi-research-synth.txt
Synthesize current-facts research from multiple providers.
... (full block from above) ...
EOF

# 3. Fan + synthesize
bash ~/.claude/scripts/multi-ask.sh \
    -p claude,gemini,codex \
    -s \
    -P /tmp/multi-research-synth.txt \
    -t 240 \
    -f /tmp/multi-research-prompt.txt
```

If gemini quota exhausted today, swap `-p claude,gemini,codex` → `-p claude,codex` and prepend the staleness-risk caveat to the output.

## Output shape

Present the synthesis directly. Lead with SOURCED FACTS, then DISAGREEMENTS (if any), then SYNTHESIS recommendation. Cite the multi-ask run ID and output directory at the bottom for Clay's audit trail.

## Exit code handling

- `0` → present synthesis as-is
- `3` → partial provider success: present synthesis, prepend a `⚠ Partial fan` note listing which providers failed
- `4` → synthesis failed: present the concatenated raw responses with a `⚠ Synthesis failed` header
- `2` → all providers failed: report failure to Clay with the log path for debugging
````

- [ ] **Step 2: Smoke test the skill end-to-end**

Construct a test prompt that simulates Clay's "research X" workflow:

```bash
echo "What is the current best Kotlin Multiplatform library for cross-platform audio playback as of mid-2026? Include version, last-release date, and whether it supports gapless playback." > /tmp/test-research-prompt.txt

cat > /tmp/test-research-synth.txt <<'EOF'
Synthesize current-facts research from multiple providers.

1. SOURCED FACTS: List facts with explicit sources (URLs, dates, version numbers). Group by topic. Mark source as [web], [training-data], or [inferred].
2. INFERENCE: Provider claims without explicit sourcing. Flag as inference. Include reasoning.
3. DISAGREEMENTS: Provider claims that contradict each other. Surface with ⚠ and list all positions.
4. STALENESS RISK: For each non-web-sourced claim, note training cutoff vs claim recency. Flag claims about post-2025 events sourced only from training data.
5. SYNTHESIS: Unified position with confidence level (high/medium/low) per major claim.

Be terse. No preamble. Markdown headers.
EOF

bash ~/Projects/multi-ask/scripts/multi-ask.sh \
    -p claude,codex,ollama \
    -s \
    -P /tmp/test-research-synth.txt \
    -t 240 \
    -f /tmp/test-research-prompt.txt > /tmp/test-research.out 2>&1

echo "exit=$?"
grep -c "SOURCED FACTS\|DISAGREEMENTS\|SYNTHESIS\|STALENESS" /tmp/test-research.out
```

Expected:
- `exit=0` (or `3` if a provider failed)
- Count ≥ 2 (synthesis honored the instructions and produced at least two of the expected headers)

NOTE: Test uses ollama instead of gemini because gemini quota is exhausted today. Skill itself documents the full 3-way fan with gemini.

---

### Task 3: Build `/multi:prior-art` skill

**Files:**
- Create: `~/Projects/multi-ask/skills/multi-prior-art/SKILL.md`

- [ ] **Step 1: Create the skill directory and file**

```bash
mkdir -p ~/Projects/multi-ask/skills/multi-prior-art
```

Write the file `~/Projects/multi-ask/skills/multi-prior-art/SKILL.md` with this exact content:

````markdown
---
name: multi-prior-art
description: Pre-build discovery — "has anyone already solved this?" Fans the problem statement to gemini (web search for existing solutions) + claude (synthesis of approaches) + codex (code-search bias for libraries). Synthesis ranks existing solutions by maturity and stack fit, then estimates NIH risk. Use BEFORE starting implementation of a new feature to avoid reinvention. Triggers on "what should I use for X", "is there a library that does Y", "should I build or buy Z", or when Clay describes a feature he is about to build.
---

# multi:prior-art — Pre-build discovery

## When to use this skill

- Clay is about to build a feature and you want to surface existing alternatives first
- "What should I use for X?" / "Is there a library for Y?" / "Has anyone solved Z?"
- NIH-risk audits before greenfield work in Kiln (Kotlin Multiplatform), Maestro (Python MCP server), Clayworks (distribution), Gramophone (caregiver UX), QuibbleRace-Mod (Flash AS3), Skyrim Papyrus
- NOT for: open research without a specific build target (use `multi:research`), architectural decisions where alternatives are already known (use `multi:decide`)

## Fan pattern

Providers: **claude + gemini + codex** (3-way). Each provider gets the same problem statement but with different framing emphasis.

If gemini quota exhausted, fall back to `-p claude,codex` (note: weaker discovery — flag in output).

## Synthesis instructions

```
Synthesize prior-art discovery from multiple providers.

1. EXISTING SOLUTIONS: List each by name with URL/repo + 1-line description. Group by maturity: PRODUCTION-READY / EXPERIMENTAL / ABANDONED.
2. STACK FIT: For each, evaluate fit against Clay's stack — Kotlin Multiplatform (Kiln), Python+FastMCP (Maestro), PowerShell (automation), Flash AS3 (QuibbleRace), Papyrus (Skyrim). Only mention stacks relevant to the problem.
3. NIH RISK: Estimate cost-gap between "adopt existing" vs "build from scratch". HIGH NIH-RISK = small gap (adoption clearly better). LOW NIH-RISK = large gap (custom build defensible).
4. RECOMMENDED PATH: One of {adopt-X, fork-X, learn-from-X-then-build, build-from-scratch}. One-line rationale.
5. RED FLAGS: License issues, abandoned maintenance, unmaintained dependencies, security history.

Be terse. No preamble. Markdown headers.
```

## Invocation pattern

```bash
echo "<PROBLEM STATEMENT: what Clay is about to build>" > /tmp/multi-prior-art-prompt.txt

cat > /tmp/multi-prior-art-synth.txt <<'EOF'
Synthesize prior-art discovery from multiple providers.
... (full block from above) ...
EOF

bash ~/.claude/scripts/multi-ask.sh \
    -p claude,gemini,codex \
    -s \
    -P /tmp/multi-prior-art-synth.txt \
    -t 240 \
    -f /tmp/multi-prior-art-prompt.txt
```

## Output shape

Lead with RECOMMENDED PATH (the actionable answer). Then EXISTING SOLUTIONS table. Then RED FLAGS if any. Synthesis run ID at bottom for audit.

## Exit code handling

Same as `multi:research` (see that skill's Exit code handling section).
````

- [ ] **Step 2: Smoke test**

```bash
echo "I want to build a local-only music player for Android+desktop with FLAC/MP3 support, gapless playback, and a simple library scanner. What libraries exist that I should consider before writing this from scratch?" > /tmp/test-prior-art-prompt.txt

cat > /tmp/test-prior-art-synth.txt <<'EOF'
Synthesize prior-art discovery from multiple providers.

1. EXISTING SOLUTIONS: List each by name with URL/repo + 1-line description. Group by maturity: PRODUCTION-READY / EXPERIMENTAL / ABANDONED.
2. STACK FIT: For each, evaluate fit against Clay's stack — Kotlin Multiplatform (Kiln), Python+FastMCP (Maestro), PowerShell (automation), Flash AS3 (QuibbleRace), Papyrus (Skyrim). Only mention stacks relevant to the problem.
3. NIH RISK: Estimate cost-gap between "adopt existing" vs "build from scratch". HIGH NIH-RISK = small gap (adoption clearly better). LOW NIH-RISK = large gap (custom build defensible).
4. RECOMMENDED PATH: One of {adopt-X, fork-X, learn-from-X-then-build, build-from-scratch}. One-line rationale.
5. RED FLAGS: License issues, abandoned maintenance, unmaintained dependencies, security history.

Be terse. No preamble. Markdown headers.
EOF

bash ~/Projects/multi-ask/scripts/multi-ask.sh \
    -p claude,codex,ollama \
    -s \
    -P /tmp/test-prior-art-synth.txt \
    -t 240 \
    -f /tmp/test-prior-art-prompt.txt > /tmp/test-prior-art.out 2>&1

echo "exit=$?"
grep -c "EXISTING SOLUTIONS\|RECOMMENDED PATH\|NIH RISK" /tmp/test-prior-art.out
```

Expected: `exit=0` (or `3`); count ≥ 2.

---

### Task 4: Build `/multi:decide` skill

**Files:**
- Create: `~/Projects/multi-ask/skills/multi-decide/SKILL.md`

- [ ] **Step 1: Create the skill directory and file**

```bash
mkdir -p ~/Projects/multi-ask/skills/multi-decide
```

Write the file `~/Projects/multi-ask/skills/multi-decide/SKILL.md` with this exact content:

````markdown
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
````

- [ ] **Step 2: Smoke test**

```bash
echo "Should Kiln's music library scanner store metadata in SQLite or in JSON files on disk? Kiln is a Kotlin Multiplatform app targeting Android + desktop. Library sizes will be 5k-50k tracks. Read-heavy access pattern, writes only during scan. Local-only — no sync. What's the right architecture?" > /tmp/test-decide-prompt.txt

cat > /tmp/test-decide-synth.txt <<'EOF'
Synthesize a locked architectural decision from multiple providers.

Output an ADR-shaped artifact:

# Decision: <short title>

## Context
Plain statement of the problem and constraints. Facts only.

## Decision
The chosen path. One sentence.

## Rationale
2-3 bullets.

## Consequences
- POSITIVE
- NEGATIVE

## Dissent ⚠
Provider positions that disagreed. Preserve verbatim.

## Engram save block
Format: topic / type / content (3-line content).

ESCALATION GUARD: If providers fundamentally disagree, output "NO CONSENSUS — escalate to Clay" and list positions.

Be terse. No preamble.
EOF

bash ~/Projects/multi-ask/scripts/multi-ask.sh \
    -p claude,codex,ollama \
    -s \
    -P /tmp/test-decide-synth.txt \
    -t 240 \
    -f /tmp/test-decide-prompt.txt > /tmp/test-decide.out 2>&1

echo "exit=$?"
grep -c "Decision\|Context\|Rationale\|Consequences\|Dissent" /tmp/test-decide.out
```

Expected: `exit=0` (or `3`); count ≥ 3 (synthesis honored ADR structure).

---

### Task 5: Build `/multi:falsify` skill

**Files:**
- Create: `~/Projects/multi-ask/skills/multi-falsify/SKILL.md`

- [ ] **Step 1: Create the skill directory and file**

```bash
mkdir -p ~/Projects/multi-ask/skills/multi-falsify
```

Write the file `~/Projects/multi-ask/skills/multi-falsify/SKILL.md` with this exact content:

````markdown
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
    -f /tmp/multi-falsify-prompt.txt
```

## Output shape

Lead with the top-3 highest-rank failure modes (severity × likelihood). Then full table. Then UNANSWERED RISKS section if any. Synthesis run ID at bottom.

## Exit code handling

Same as `multi:research`. Additionally: if all providers respond with reassurance/validation despite the adversarial framing, that's a meta-failure — flag explicitly to Clay (providers may be hitting safety training).
````

- [ ] **Step 2: Smoke test**

```bash
cat > /tmp/test-falsify-prompt.txt <<'EOF'
ADVERSARIAL FRAMING — your task is to ATTACK the proposal below, NOT validate it.

Find every plausible failure mode. Find every constraint the author missed. Find every operational risk.

DO NOT include reassurance. DO NOT say "this is reasonable but...". DO NOT offer alternatives — only failure modes.

PROPOSAL TO ATTACK:
I'm going to store all 50,000 user-uploaded files (avg 5MB each) in a single SQLite database BLOB column on a single-machine Maestro deployment. No backup, no replication, no chunking. SQLite has a 2TB theoretical limit so this should be fine for ~10 years of usage.
EOF

cat > /tmp/test-falsify-synth.txt <<'EOF'
Synthesize an adversarial pre-mortem from multiple providers.

CRITICAL: SUPPRESS CONSENSUS AND AGREEMENT. The goal is failure modes, not validation. If providers agree the proposal is fine, that itself is a failure mode (groupthink — flag it).

1. FAILURE MODES: List every distinct failure mode any provider raised. Deduplicate by SIMILARITY, not by majority.
2. RANK: Sort by likelihood × blast radius. Top of list = highest priority risks. Use HIGH/MEDIUM/LOW.
3. DETECTION: For each failure mode, what early signal would surface it?
4. MITIGATION: One-line mitigation per failure mode. If none exists, mark "ACCEPT or AVOID-FEATURE".
5. UNANSWERED RISKS: Risks providers raised but couldn't characterize.

Be terse. No preamble. NO REASSURANCE. Adversarial framing throughout.
EOF

bash ~/Projects/multi-ask/scripts/multi-ask.sh \
    -p claude,codex,ollama \
    -s \
    -P /tmp/test-falsify-synth.txt \
    -t 240 \
    -f /tmp/test-falsify-prompt.txt > /tmp/test-falsify.out 2>&1

echo "exit=$?"
grep -c "FAILURE MODES\|HIGH\|MEDIUM\|MITIGATION" /tmp/test-falsify.out
```

Expected: `exit=0` (or `3`); count ≥ 3. The 50k-files-in-SQLite proposal is deliberately weak — providers should surface multiple failure modes (write contention, backup difficulty, BLOB performance, no replication, single-machine SPOF).

---

### Task 6: Build `/multi:diff-review` skill + helper script

**Files:**
- Create: `~/Projects/multi-ask/scripts/multi-diff-review.sh`
- Create: `~/Projects/multi-ask/skills/multi-diff-review/SKILL.md`

- [ ] **Step 1: Create the helper script**

Write `~/Projects/multi-ask/scripts/multi-diff-review.sh` with this exact content:

```bash
#!/usr/bin/env bash
# multi-diff-review.sh — Multi-reviewer parallel code review of staged git diff.
# Composes multi-ask.sh with diff capture + empty-diff guard + token cap.
#
# Usage:
#   multi-diff-review.sh                    # review staged diff
#   multi-diff-review.sh --unstaged         # review unstaged diff
#   multi-diff-review.sh --commit HEAD      # review specific commit/range

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DIFF_MODE="staged"
COMMIT_REF=""
PROVIDERS="claude,codex"
TIMEOUT=180

while [[ $# -gt 0 ]]; do
    case "$1" in
        --unstaged) DIFF_MODE="unstaged"; shift ;;
        --commit)   DIFF_MODE="commit"; COMMIT_REF="$2"; shift 2 ;;
        -p)         PROVIDERS="$2"; shift 2 ;;
        -t)         TIMEOUT="$2"; shift 2 ;;
        -h|--help)
            cat <<'EOF'
Usage: multi-diff-review.sh [--unstaged | --commit REF] [-p PROVIDERS] [-t TIMEOUT]

Review code changes via multi-provider parallel review.

Options:
  --unstaged       Review unstaged changes (default: staged)
  --commit REF     Review specific commit or range (e.g. HEAD~3..HEAD)
  -p PROVIDERS     Comma-separated provider list (default: claude,codex)
  -t SECONDS       Per-provider timeout (default: 180)

Exits early with "No diff" if there's nothing to review.
EOF
            exit 0 ;;
        *) echo "ERROR: unknown arg: $1" >&2; exit 1 ;;
    esac
done

# Capture diff
case "$DIFF_MODE" in
    staged)   DIFF=$(git diff --staged) ;;
    unstaged) DIFF=$(git diff) ;;
    commit)   DIFF=$(git diff "$COMMIT_REF") ;;
esac

if [[ -z "$DIFF" ]]; then
    echo "No diff to review (mode: $DIFF_MODE). Nothing to do."
    exit 0
fi

# Build prompt
PROMPT_FILE=$(mktemp -t multi-diff-review-prompt-XXXXXX.txt)
SYNTH_FILE=$(mktemp -t multi-diff-review-synth-XXXXXX.txt)
trap 'rm -f "$PROMPT_FILE" "$SYNTH_FILE"' EXIT

{
    echo "Review the staged diff below for correctness bugs, security issues, and obvious problems."
    echo "Focus on: logic errors, missing edge cases, security vulnerabilities (injection, auth, secrets leakage), race conditions."
    echo "Skip: style preferences, opinions on naming, refactoring suggestions."
    echo "If the diff looks fine, say so explicitly."
    echo ""
    echo "DIFF:"
    echo "─────"
    echo "$DIFF"
} > "$PROMPT_FILE"

cat > "$SYNTH_FILE" <<'EOF'
Synthesize a multi-reviewer code review.

INPUT: Each provider reviewed the same diff.

LGTM CHECK: If ALL reviewers say the diff is fine (no correctness/security issues raised), output ONLY the single line "LGTM" and stop.

Otherwise:

1. AGREEMENTS: Issues both/all reviewers raised. HIGH CONFIDENCE.
2. DISAGREEMENTS ⚠: Issues one reviewer raised but others didn't. List all provider positions per issue.
3. PRIORITY: Sort issues by severity: CORRECTNESS > SECURITY > MAINTAINABILITY > STYLE. Skip style entirely.
4. FILE:LINE: Cite specific file:line refs when providers gave them. Format: `path/to/file.ext:42`.

Be terse. No preamble. Skip praise. Issues only.
EOF

# Fan to providers
bash "$SCRIPT_DIR/multi-ask.sh" \
    -p "$PROVIDERS" \
    -s \
    -P "$SYNTH_FILE" \
    -t "$TIMEOUT" \
    -f "$PROMPT_FILE"
```

Make it executable:
```bash
chmod +x ~/Projects/multi-ask/scripts/multi-diff-review.sh
```

- [ ] **Step 2: Create the skill file**

```bash
mkdir -p ~/Projects/multi-ask/skills/multi-diff-review
```

Write `~/Projects/multi-ask/skills/multi-diff-review/SKILL.md` with this exact content:

````markdown
---
name: multi-diff-review
description: Pre-commit local gate — multi-provider parallel code review of staged git diff. Fans to claude + codex (skip gemini, less code-shaped; skip ollama by default). Synthesis surfaces correctness/security disagreements only; outputs LGTM and exits if all reviewers agree. Use as a 30-second pre-commit gate before pushing nontrivial changes. Triggers on "review my diff", "check this before I commit", "what could break in my staged changes", or proactively after Clay stages a nontrivial set of changes.
---

# multi:diff-review — Multi-reviewer local code review gate

## When to use this skill

- Clay has staged changes and is about to commit/push
- Pre-PR review (faster + cheaper than full `/octo:review` which posts PR comments)
- Code changes in Kiln, Maestro, Clayworks, or the multi-ask scripts themselves
- NOT for: full PR review with line comments (still use `/octo:review` for that — until Phase 4 removes octo entirely, then consider extending this skill)

## Fan pattern

Default: **claude + codex** (2-way). Ollama excluded by default — small models miss subtle bugs. Add ollama via `-p claude,codex,ollama` for cheap sanity passes on simple diffs.

Gemini also excluded — less code-shaped than claude/codex, slower for review work.

## Invocation pattern

Use the helper script:

```bash
~/.claude/scripts/multi-diff-review.sh
```

Or for unstaged review:
```bash
~/.claude/scripts/multi-diff-review.sh --unstaged
```

Or for a specific commit/range:
```bash
~/.claude/scripts/multi-diff-review.sh --commit HEAD~1..HEAD
```

The helper:
1. Captures the diff
2. Exits with "No diff to review" if empty (no-op early-exit, exit 0)
3. Writes prompt + synthesis-instructions tmpfiles
4. Calls multi-ask.sh -p claude,codex -s -P <synth>
5. Emits LGTM and stops if reviewers agree, otherwise emits the disagreement-focused synthesis

## Output shape

If LGTM: a single "LGTM" line. Present that as-is to Clay.

If issues raised: lead with PRIORITY-sorted list. Cite file:line refs. Skip provider attribution unless DISAGREEMENTS section requires it.

Recommend next action: "Address issues then re-run, or commit if intentional."

## Exit code handling

Same as `multi:research`. Note: an "all reviewers happy" outcome still exits 0; LGTM is in the synthesis output, not the exit code.
````

- [ ] **Step 3: Smoke test — happy path (no issues)**

Create a deliberately benign diff and run the review:

```bash
# Stage a trivial benign change in this project
cd ~/Projects/multi-ask
echo "" >> README.md  # add trailing newline
git add README.md

bash ~/Projects/multi-ask/scripts/multi-diff-review.sh -p claude,codex -t 120 > /tmp/test-diff-review-happy.out 2>&1
echo "exit=$?"
grep -c "LGTM\|AGREEMENT" /tmp/test-diff-review-happy.out

# Cleanup
git restore --staged README.md
git restore README.md
```

Expected: `exit=0`. The output should contain LGTM or no significant issues raised.

- [ ] **Step 4: Smoke test — empty diff guard**

```bash
cd ~/Projects/multi-ask
# Ensure nothing is staged
git restore --staged . 2>/dev/null || true
bash ~/Projects/multi-ask/scripts/multi-diff-review.sh -p claude,codex 2>&1
echo "exit=$?"
```

Expected: `No diff to review (mode: staged). Nothing to do.` and `exit=0`.

- [ ] **Step 5: Smoke test — synthetic buggy diff**

```bash
# Create a diff with an obvious bug (SQL injection via string concat)
cat > /tmp/buggy-snippet.py <<'EOF'
def get_user(user_id):
    query = "SELECT * FROM users WHERE id = " + str(user_id)
    return db.execute(query)
EOF

cd /tmp
git init -q diff-test 2>/dev/null || true
cd diff-test
cp /tmp/buggy-snippet.py app.py
git add app.py
bash ~/Projects/multi-ask/scripts/multi-diff-review.sh -p claude,codex -t 180 > /tmp/test-diff-review-buggy.out 2>&1
echo "exit=$?"
grep -ci "injection\|sql\|sanitiz\|parameter" /tmp/test-diff-review-buggy.out
```

Expected: `exit=0`; count ≥ 1 (reviewers flag the SQL injection vector).

---

### Task 7: Build `/multi:freshness-check` skill

**Files:**
- Create: `~/Projects/multi-ask/skills/multi-freshness-check/SKILL.md`

- [ ] **Step 1: Create the skill directory and file**

```bash
mkdir -p ~/Projects/multi-ask/skills/multi-freshness-check
```

Write `~/Projects/multi-ask/skills/multi-freshness-check/SKILL.md` with this exact content:

````markdown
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
````

- [ ] **Step 2: Smoke test**

```bash
echo "Is the OpenAI API still requiring 'Bearer ' prefix for the Authorization header in 2026? And is gpt-4 still being served, or has it been deprecated in favor of gpt-4o / gpt-5?" > /tmp/test-freshness-prompt.txt

cat > /tmp/test-freshness-synth.txt <<'EOF'
Synthesize a freshness-divergence check across providers with different freshness profiles.

INPUT: claude (training cutoff Jan 2026, reasoning), gemini (web-grounded real-time), codex (training cutoff late 2025, code-search bias).

1. CONVERGENCE: Where do ALL providers agree?
2. DIVERGENCE ⚠: Where do providers disagree? Web-grounded differing from training-cutoff = STALE-KNOWLEDGE RISK.
3. DATES/VERSIONS: Pull all explicit dates, version numbers, URLs. Rank by recency.
4. RECOMMENDATION: For each divergence, identify the most likely correct answer + 1-line rationale.

GEMINI-UNAVAILABLE MODE: If only training-data providers responded, output "⚠ DEGRADED FRESHNESS CHECK — gemini unavailable." then synthesize best-effort.

Be terse. No preamble.
EOF

bash ~/Projects/multi-ask/scripts/multi-ask.sh \
    -p claude,codex,ollama \
    -s \
    -P /tmp/test-freshness-synth.txt \
    -t 180 \
    -f /tmp/test-freshness-prompt.txt > /tmp/test-freshness.out 2>&1

echo "exit=$?"
grep -c "CONVERGENCE\|DIVERGENCE\|DEGRADED\|RECOMMENDATION" /tmp/test-freshness.out
```

Expected: `exit=0` (or `3`); count ≥ 2. Without gemini, output should ideally flag the DEGRADED state — but even without that, the structural headers should appear.

---

## Task 8: Deploy all skills via install.sh

**Files:**
- Run: `~/Projects/multi-ask/install.sh`

- [ ] **Step 1: Dry-run preview**

```bash
bash ~/Projects/multi-ask/install.sh --dry-run
```

Expected output should list:
- `↻ multi-ask.sh (will update)` (from Task 1)
- `+ multi-diff-review.sh (new)` (from Task 6)
- `[multi-research] + SKILL.md (new)`
- `[multi-prior-art] + SKILL.md (new)`
- `[multi-decide] + SKILL.md (new)`
- `[multi-falsify] + SKILL.md (new)`
- `[multi-diff-review] + SKILL.md (new)`
- `[multi-freshness-check] + SKILL.md (new)`
- `Changes: 8`

- [ ] **Step 2: Real deploy**

```bash
bash ~/Projects/multi-ask/install.sh
```

Expected: same output as dry-run, no `(dry-run)` line, final line `Install complete.`

- [ ] **Step 3: Confirm deployment**

```bash
ls -la ~/.claude/skills/multi-*/SKILL.md
ls -la ~/.claude/scripts/multi-diff-review.sh
```

Expected: 6 SKILL.md files listed, 1 helper script listed with executable bit set.

---

## Task 9: End-to-end smoke test of deployed skills

**Files:** None modified — runs against deployed paths.

- [ ] **Step 1: Verify all 6 skill markdown files load**

```bash
for skill in multi-research multi-prior-art multi-decide multi-falsify multi-diff-review multi-freshness-check; do
    echo "── $skill ──"
    head -5 ~/.claude/skills/$skill/SKILL.md
    echo ""
done
```

Expected: each skill's frontmatter (`---`, `name:`, `description:`) appears in the first 5 lines.

- [ ] **Step 2: Verify multi-ask.sh -P flag works against deployed copy**

```bash
~/.claude/scripts/multi-ask.sh -h | grep -- '-P FILE'
```

Expected: the `-P FILE` line is present.

- [ ] **Step 3: Verify multi-diff-review.sh helper is executable and reachable**

```bash
~/.claude/scripts/multi-diff-review.sh --help | head -10
```

Expected: usage block prints.

- [ ] **Step 4: Aggregate skill-test summary**

Compile results from Tasks 2-7 Step 2 smoke tests into a summary table:

```bash
echo "=== Phase 1 skill smoke-test results ==="
for skill in multi-research multi-prior-art multi-decide multi-falsify multi-diff-review multi-freshness-check; do
    case "$skill" in
        multi-research)        TEST_OUT=/tmp/test-research.out ;;
        multi-prior-art)       TEST_OUT=/tmp/test-prior-art.out ;;
        multi-decide)          TEST_OUT=/tmp/test-decide.out ;;
        multi-falsify)         TEST_OUT=/tmp/test-falsify.out ;;
        multi-diff-review)     TEST_OUT=/tmp/test-diff-review-happy.out ;;
        multi-freshness-check) TEST_OUT=/tmp/test-freshness.out ;;
    esac
    if [[ -f "$TEST_OUT" ]]; then
        OUTDIR=$(grep -oE '/tmp/multi-ask-[A-Za-z0-9]+' "$TEST_OUT" | head -1)
        SUCC=$(grep "^Fan:" "$TEST_OUT" | head -1)
        printf "  %-25s out=%s %s\n" "$skill" "$OUTDIR" "$SUCC"
    else
        printf "  %-25s [MISSING TEST OUTPUT]\n" "$skill"
    fi
done
```

This produces the summary that will be surfaced to Clay in Task 11.

---

## Task 10: Update README.md and ARCHITECTURE.md

**Files:**
- Modify: `~/Projects/multi-ask/README.md:30-36` (status table)
- Modify: `~/Projects/multi-ask/ARCHITECTURE.md:114-120` (future direction → current status)

- [ ] **Step 1: Update README status table**

Edit `~/Projects/multi-ask/README.md`. Replace the line:
```
| 1 | `/multi:*` slash-command wrapper skills | ⏳ Handoff written, awaiting fresh session |
```

with:
```
| 1 | `/multi:*` slash-command wrapper skills | ✅ Shipped 2026-05-22 (6 skills: research, prior-art, decide, falsify, diff-review, freshness-check) |
```

- [ ] **Step 2: Update ARCHITECTURE.md**

In `~/Projects/multi-ask/ARCHITECTURE.md`, in the "Future direction" section (around lines 114-120):

Replace the line:
```
- **v0.2:** Phase 1 slash-skills (`/multi:research`, `/multi:debate`, `/multi:review`)
```

with:
```
- **v0.2 (shipped 2026-05-22):** Phase 1 slash-skills — multi-research, multi-prior-art, multi-decide, multi-falsify, multi-diff-review, multi-freshness-check. See `skills/<name>/SKILL.md` for each.
```

Also add a new section after the "Synthesis prompt template" section (after line ~113):

```markdown
## Per-wrapper synthesis instructions (`-P FILE` flag)

Wrapper skills (Phase 1) each require a different synthesis prompt. Rather than fork `multi-ask.sh` per wrapper, the orchestrator accepts a `-P FILE` flag that replaces the default "YOUR TASK" block. The wrapper skill writes its instructions to a tmpfile and passes it via `-P`.

If `-P` is omitted, `multi-ask.sh` uses its default synthesis template (consensus / disagreements / unique insights / synthesizer addition).

This keeps `multi-ask.sh` the single source of synthesis orchestration while allowing arbitrary output-shape customization per wrapper.
```

- [ ] **Step 3: Quick sanity check the doc updates**

```bash
grep -A 2 "Phase | Description" ~/Projects/multi-ask/README.md | head -10
grep "v0.2" ~/Projects/multi-ask/ARCHITECTURE.md
grep "Per-wrapper synthesis" ~/Projects/multi-ask/ARCHITECTURE.md
```

Expected: each grep returns matching lines.

---

## Task 11: Commit Phase 1 + report to Clay (STOP gate)

**Files:** None modified — commits + surfaces.

- [ ] **Step 1: Git status check**

```bash
cd ~/Projects/multi-ask
git status
```

Expected: modifications to scripts/multi-ask.sh, README.md, ARCHITECTURE.md; new files in scripts/multi-diff-review.sh, docs/plans/, skills/multi-*/SKILL.md.

- [ ] **Step 2: Stage all Phase 1 artifacts**

```bash
cd ~/Projects/multi-ask
git add scripts/multi-ask.sh scripts/multi-diff-review.sh
git add skills/
git add docs/plans/
git add README.md ARCHITECTURE.md
git status
```

Expected: all Phase 1 files staged, nothing else.

- [ ] **Step 3: Commit (single commit for the phase)**

```bash
cd ~/Projects/multi-ask
git commit -m "$(cat <<'EOF'
Phase 1 — Ship 6 /multi:* wrapper skills + multi-ask.sh -P flag

Wrapper skills, each invoking multi-ask.sh with custom synthesis instructions:
- multi-research        — current-facts research w/ citation discipline
- multi-prior-art       — pre-build discovery, NIH-risk audit
- multi-decide          — ADR-shaped decision lock + engram-save block
- multi-falsify         — adversarial pre-mortem, consensus-suppressed
- multi-diff-review     — pre-commit gate, LGTM early-exit (helper script)
- multi-freshness-check — stale-knowledge divergence probe

Orchestrator: multi-ask.sh gains -P FILE to override default YOUR TASK block.

Phase 1 of the octo→multi-ask migration (see docs/handoffs/).

Co-Authored-By: Claude Opus 4.7 (1M context) <noreply@anthropic.com>
EOF
)"
```

Expected: commit succeeds. Hash printed.

- [ ] **Step 4: Verify commit**

```bash
cd ~/Projects/multi-ask
git log --oneline -1
git show --stat HEAD | head -20
```

Expected: top commit is the Phase 1 commit; stat shows 6 SKILL.md created, multi-diff-review.sh created, multi-ask.sh modified, README/ARCHITECTURE/docs modified.

- [ ] **Step 5: DO NOT PUSH — surface to Clay first**

The handoff explicitly requires a STOP gate after Phase 1. Do NOT run `git push` yet. Surface the following summary to Clay:

```
Phase 1 complete (local commit; not pushed).

Shipped:
- 6 /multi:* wrapper skills at ~/.claude/skills/multi-{research,prior-art,decide,falsify,diff-review,freshness-check}/SKILL.md
- multi-ask.sh: added -P FILE flag for per-wrapper synthesis instructions
- multi-diff-review.sh helper script for diff capture + empty-diff guard
- README + ARCHITECTURE updated

Validated:
- multi-ask.sh -P flag: smoke test + negative tests passed
- Each of 6 skills: real-prompt smoke test passed (Task 9 summary table)
- install.sh deployed cleanly (8 changes)

At risk:
- Gemini-dependent fan patterns (multi-research, multi-prior-art, multi-decide, multi-falsify, multi-freshness-check) tested with claude+codex+ollama substitute. After gemini quota resets, re-test with the documented 3-way fan.
- multi-freshness-check DEGRADED mode (when gemini unavailable) is untested live — synthesis instruction includes the fallback wording but no real degraded-run was captured.

Greenlight to push origin master + proceed to Phase 2 (CLAUDE.md Decision Matrix)?
```

After Clay greenlights:

```bash
cd ~/Projects/multi-ask
git push origin master
```

---

## Self-Review (post-write checklist)

**1. Spec coverage:** Cross-check against the handoff's Phase 1 success criteria:

| Handoff requirement | Plan task |
|---|---|
| 3+ /multi:* skills exist at ~/.claude/skills/multi-*/SKILL.md | Tasks 2-7 (6 skills, all deployed in Task 8) |
| Each tested with a real prompt, output captured | Tasks 2-7 Step 2; aggregated in Task 9 Step 4 |
| Self-validation prompt's synthesis informed the skill mix | Already done pre-plan; Phase 1 wrapper set reflects synthesizer + Clay's addition (/multi:research) |
| Clay greenlit to proceed | Task 11 Step 5 (explicit STOP) |

All covered.

**2. Placeholder scan:** All synthesis-instructions blocks are written out in full in each SKILL.md content section. No "(full block above)" stub appears in actual SKILL.md files — only in `cat <<'EOF'` test snippets where the block IS shown immediately prior. ✓

**3. Type consistency:**
- Synthesis-instructions file paths are consistently `/tmp/multi-<skill>-synth.txt` or tmpfiles via `mktemp` (in the diff-review helper). ✓
- Provider list strings consistently use `claude,gemini,codex` for documentation and `claude,codex,ollama` for Phase 1 tests (gemini-quota workaround). Both are explicit in the SKILL.md files. ✓
- `multi-ask.sh -P` flag: ALL skills use `-P` (not `-P=` or `--prompt-instructions`). ✓
- `-t TIMEOUT` is consistent: 240s for synthesis-heavy wrappers, 180s for diff-review/freshness, 60s for the -P smoke test. ✓

**4. Sequencing dependencies:**
- Task 1 (multi-ask.sh -P flag) blocks Tasks 2-7's Step 2 tests (they invoke multi-ask.sh with -P). ✓ Plan executes Task 1 first.
- Tasks 2-7 (SKILL.md builds) are parallel-eligible. ✓ Marked as such.
- Task 8 (deploy) blocks Task 9 (deployed-path smoke tests). ✓ Plan sequences them.
- Task 11 (commit + push) blocks on greenlight, NOT auto-pushed. ✓ Explicit STOP gate documented.

**5. Gemini-quota constraint:** Every Phase 1 test invocation uses `-p claude,codex,ollama` explicitly. The SKILL.md files document the full gemini-included fan for normal use. ✓

All checks passed.

---

## Execution Handoff

**Plan complete and saved to `~/Projects/multi-ask/docs/plans/2026-05-22-phase1-wrapper-skills.md`.**

Per the handoff Step 1.2, this plan uses **superpowers:subagent-driven-development** for the parallel skill-build block (Tasks 2-7). Tasks 1, 8, 9, 10, 11 execute sequentially in the main session.

Awaiting Clay's greenlight on the plan before invoking subagent-driven-development for the parallel block.
