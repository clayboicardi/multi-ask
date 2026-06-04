# Sage Mode v3 — Eval-First Prototype Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Build the *minimum* needed to answer one question with data: **does the cross-examination round (R1+R2) catch real defects that independent fan-out (R1) and a strong solo model (A) miss — without a false-positive blowup?**

**Architecture:** A thin bash orchestrator (`sage.sh`) composes the existing `ask-codex.sh`/`ask-gemini.sh` primitives into Round 1 (independent adversarial review of a diff → findings JSON) and optional Round 2 (bounded cross-examination → revised findings JSON). A seeded-defect **eval harness** runs three *blind, equal-budget* conditions (A = Claude-solo+self-critique via a subagent; B = R1-only; C = R1+R2) over fixtures with *known planted defects*, then a **blind scorer** matches findings to the defect manifest and applies the spec's decision rule. The prototype lives in `experiments/sage/` (git-tracked, NOT deployed to `~/.claude/scripts/`) so unproven code never ships.

**Tech Stack:** Bash (Git-Bash on Windows) + `jq` for JSON; reuses `~/.claude/scripts/ask-codex.sh` + `ask-gemini.sh`; Claude baseline + scoring run by CC via the Agent tool (because `ask-claude.sh` / `claude -p` is timing out in this env). No daemon, no new deps beyond `jq`.

**Right-sizing note (exploratory):** TDD is applied to the two load-bearing *deterministic* units whose correctness the eval's validity depends on — the **findings parser** and the **blind scorer**. The LLM-call orchestration is validated by a fake-worker smoke test, not exhaustive unit tests. If the gate fails, this code is discarded; do not gold-plate.

---

## Pre-flight

- [ ] **Confirm `jq` is available** (used throughout for JSON).

Run: `jq --version`
Expected: a version string (e.g. `jq-1.7`). If missing, STOP and install `jq` (Git-Bash: it ships with recent Git for Windows; else `winget install jqlang.jq`).

- [ ] **Confirm the two worker primitives respond** (cheap liveness, ~ASCII).

Run: `printf 'reply OK' | bash ~/.claude/scripts/ask-codex.sh "reply with exactly: OK"; echo "---"; bash ~/.claude/scripts/ask-gemini.sh "reply with exactly: OK"`
Expected: both print `OK`-ish. (codex confirmed live this session; gemini healthy.)

---

## File Structure

```
experiments/sage/
  lib_sage.sh          # pure functions: schema, prompt assembly, parse, merge — sourced by sage.sh + tests
  sage.sh              # orchestrator CLI: sage.sh --diff <f> --mode r1|r1r2 --roster codex,gemini --out <dir>
  run-eval.sh          # runs conditions B + C over a fixture, writes findings_{B,C}.json
  score.sh             # blind tally: given judged.json (TP/FP/miss per finding), emit per-condition scores + decision
  fixtures/
    01-shallow.diff          # diff with 2-3 shallow planted defects
    01-shallow.defects.json  # manifest (NOT shown to reviewers)
    02-deep.diff             # diff with 1 DEEP/architectural defect (+ a couple shallow)
    02-deep.defects.json
  tests/
    fake-worker.sh     # stub that echoes a canned findings JSON (no LLM) — for deterministic tests
    test_lib.sh        # hand-rolled assert harness for lib_sage.sh (parser + merge)
    test_score.sh      # assert harness for score.sh tally + decision rule
  results/             # eval outputs land here (gitignored content, keep dir)
```

CC-driven (not scripted, because they need the Agent tool / human-blind judgment):
- **Condition A** (Claude-solo+self-critique) — CC dispatches a blind review subagent per fixture → `results/<fixture>/findings_A.json`.
- **Scoring** — CC anonymizes all findings across A/B/C, judges each vs the manifest (blind to condition) → `results/<fixture>/judged.json`.

---

## Task 1: Scaffold + the findings schema + fake worker

**Files:**
- Create: `experiments/sage/lib_sage.sh`
- Create: `experiments/sage/tests/fake-worker.sh`
- Create: `experiments/sage/.gitignore` (ignore `results/*` contents, keep dir)

- [ ] **Step 1: Define the findings schema + helpers in `lib_sage.sh`**

```bash
#!/usr/bin/env bash
# lib_sage.sh — pure helpers for the Sage Mode eval prototype. No LLM calls here.
set -euo pipefail

# A "finding" is one JSON object:
#   {"id":"f1","severity":"high|med|low","claim":"...","location":"path:line or 'design'","confidence":"high|med|low"}
# A reviewer's output is a JSON ARRAY of findings. We REQUIRE models to emit ONLY that array.

# sage_extract_json_array <raw_model_stdout>  -> prints the first top-level JSON array found, or '[]'
# Tolerant: models often wrap the array in prose or ```json fences.
sage_extract_json_array() {
  local raw="$1"
  # strip code fences, then grab from the first '[' to the matching last ']' (greedy, good enough for a flat array of objects)
  printf '%s' "$raw" \
    | sed -e 's/```json//g' -e 's/```//g' \
    | tr -d '\r' \
    | awk 'BEGIN{d=0;s=""} {s=s $0 "\n"} END{
        start=index(s,"["); if(start==0){print "[]"; exit}
        # find matching close by scanning
        n=length(s); depth=0; out="";
        for(i=start;i<=n;i++){c=substr(s,i,1); out=out c; if(c=="[")depth++; if(c=="]"){depth--; if(depth==0)break}}
        print out
      }'
}

# sage_validate_findings <json>  -> echoes normalized array if valid, else '[]' (never errors the caller)
sage_validate_findings() {
  local j="$1"
  if printf '%s' "$j" | jq -e 'type=="array" and all(.[]; has("claim"))' >/dev/null 2>&1; then
    printf '%s' "$j" | jq -c '[.[] | {id:(.id//("f"+(.claim|@base64|.[0:6]))), severity:(.severity//"med"), claim:.claim, location:(.location//"unspecified"), confidence:(.confidence//"med")}]'
  else
    printf '[]'
  fi
}
```

- [ ] **Step 2: Create the fake worker stub**

```bash
#!/usr/bin/env bash
# fake-worker.sh — emits a canned findings array; simulates a reviewer with no LLM call.
# Usage: fake-worker.sh <name>   (name selects a canned payload)
case "${1:-}" in
  codex) printf '[{"id":"f1","severity":"high","claim":"off-by-one in loop bound","location":"x.js:10","confidence":"high"}]' ;;
  gemini) printf '[{"id":"f1","severity":"med","claim":"missing null check","location":"x.js:4","confidence":"med"}]' ;;
  *) printf '[]' ;;
esac
```

- [ ] **Step 3: Commit**

```bash
git add experiments/sage/lib_sage.sh experiments/sage/tests/fake-worker.sh experiments/sage/.gitignore
git commit -m "feat(sage-eval): scaffold lib + findings schema + fake worker"
```

---

## Task 2: TDD the findings parser (load-bearing — eval validity depends on it)

**Files:**
- Create: `experiments/sage/tests/test_lib.sh`
- Modify: `experiments/sage/lib_sage.sh` (only if a test fails)

- [ ] **Step 1: Write failing tests**

```bash
#!/usr/bin/env bash
# test_lib.sh — hand-rolled assertions (no bats dependency).
set -uo pipefail
cd "$(dirname "$0")/.."
source ./lib_sage.sh
pass=0; fail=0
chk(){ if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; echo "  exp: $3"; echo "  got: $2"; fi; }

# 1. extracts a fenced array
raw='Here are findings:
```json
[{"claim":"bug A","location":"a.js:1"}]
```
done.'
got="$(sage_extract_json_array "$raw" | jq -c .)"
chk "fenced array" "$got" '[{"claim":"bug A","location":"a.js:1"}]'

# 2. prose with no array -> []
chk "no array" "$(sage_extract_json_array 'I found nothing actionable.' | jq -c .)" '[]'

# 3. validate fills defaults
chk "validate defaults" "$(sage_validate_findings '[{"claim":"x"}]' | jq -c '.[0].severity')" '"med"'

# 4. invalid -> []
chk "invalid -> empty" "$(sage_validate_findings '{"not":"array"}')" '[]'

echo "PASS=$pass FAIL=$fail"; [ "$fail" -eq 0 ]
```

- [ ] **Step 2: Run — expect FAIL first if the awk extractor has bugs**

Run: `bash experiments/sage/tests/test_lib.sh`
Expected: either `PASS=4 FAIL=0` (extractor correct) or specific FAIL lines. Fix `sage_extract_json_array`/`sage_validate_findings` in `lib_sage.sh` until green. (The awk balanced-bracket scan is the likely culprit; iterate on it with the failing case.)

- [ ] **Step 3: Run to verify pass**

Run: `bash experiments/sage/tests/test_lib.sh`
Expected: `PASS=4 FAIL=0`

- [ ] **Step 4: Commit**

```bash
git add experiments/sage/tests/test_lib.sh experiments/sage/lib_sage.sh
git commit -m "test(sage-eval): parser tests green"
```

---

## Task 3: `sage.sh` — Round 1 (independent review)

**Files:**
- Create: `experiments/sage/sage.sh`

- [ ] **Step 1: Write the R1 path** (worker call is swappable via `$SAGE_WORKER` so tests can inject `fake-worker.sh`)

```bash
#!/usr/bin/env bash
# sage.sh --diff <file> --mode r1|r1r2 --roster codex,gemini --out <dir>
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; source "$HERE/lib_sage.sh"
SCRIPTS="${SAGE_SCRIPTS:-$HOME/.claude/scripts}"
WORKER="${SAGE_WORKER:-}"   # set to fake-worker.sh path in tests

DIFF=""; MODE="r1"; ROSTER="codex,gemini"; OUT=""
while [ $# -gt 0 ]; do case "$1" in
  --diff) DIFF="$2"; shift 2;; --mode) MODE="$2"; shift 2;;
  --roster) ROSTER="$2"; shift 2;; --out) OUT="$2"; shift 2;;
  *) echo "unknown arg $1" >&2; exit 2;; esac; done
[ -f "$DIFF" ] || { echo "diff not found: $DIFF" >&2; exit 2; }
mkdir -p "$OUT"

REVIEW_INSTRUCTION='You are an adversarial code reviewer. Review the diff below for DEFECTS (bugs, security, logic, missing-handling). Output ONLY a JSON array of findings, each {"id","severity":"high|med|low","claim","location":"path:line or design","confidence":"high|med|low"}. Cite a concrete location or quote when possible; design-level findings may use "design". If you find nothing real, output []. Do NOT invent issues to seem thorough — false positives are penalized.'

call_reviewer() { # <name> <prompt>  -> raw stdout
  local name="$1" prompt="$2"
  if [ -n "$WORKER" ]; then "$WORKER" "$name"; return; fi
  printf '%s' "$prompt" | bash "$SCRIPTS/ask-$name.sh"
}

IFS=',' read -r -a NAMES <<< "$ROSTER"
DIFF_TEXT="$(cat "$DIFF")"
for name in "${NAMES[@]}"; do
  prompt="$REVIEW_INSTRUCTION

DIFF:
$DIFF_TEXT"
  raw="$(call_reviewer "$name" "$prompt")"
  sage_validate_findings "$(sage_extract_json_array "$raw")" > "$OUT/r1_$name.json"
done
```

- [ ] **Step 2: Smoke test R1 with the fake worker**

Run:
```bash
cd experiments/sage
printf 'diff --git a/x.js b/x.js\n+for(i=0;i<=n;i++)\n' > /tmp/t.diff
SAGE_WORKER="$PWD/tests/fake-worker.sh" bash sage.sh --diff /tmp/t.diff --mode r1 --out /tmp/sageout
jq -c . /tmp/sageout/r1_codex.json /tmp/sageout/r1_gemini.json
```
Expected: two valid findings arrays (the canned ones).

- [ ] **Step 3: Commit**

```bash
git add experiments/sage/sage.sh
git commit -m "feat(sage-eval): sage.sh Round 1 review (fan + parse)"
```

---

## Task 4: `sage.sh` — Round 2 (bounded cross-examination)

**Files:**
- Modify: `experiments/sage/sage.sh`

- [ ] **Step 1: Append the R2 path** (after the R1 loop, gated on `--mode r1r2`)

```bash
if [ "$MODE" = "r1r2" ]; then
  # build the combined R1 view (each reviewer's findings, labeled)
  R1_VIEW=""
  for name in "${NAMES[@]}"; do
    R1_VIEW="$R1_VIEW
[$name R1 findings]: $(cat "$OUT/r1_$name.json")"
  done
  XEXAM_INSTRUCTION='Below are ALL reviewers'"'"' Round-1 findings on the same diff, including yours. For each finding from OTHER reviewers, take ONE pass: if you AGREE only after independently re-checking the diff, mark it confirmed; if you DISAGREE, rebut with a concrete reason; if it makes you newly notice a real defect, add it. Do NOT agree merely because another model said so. Output ONLY a JSON array of your FINAL findings (same schema), each additionally tagged {"verdict":"keep|confirm-other|rebut|new","ref":"which other finding if applicable"}.'
  for name in "${NAMES[@]}"; do
    prompt="$XEXAM_INSTRUCTION

DIFF:
$DIFF_TEXT

ALL ROUND-1 FINDINGS:$R1_VIEW

YOUR ROUND-1 FINDINGS: $(cat "$OUT/r1_$name.json")"
    raw="$(call_reviewer "$name" "$prompt")"
    sage_validate_findings "$(sage_extract_json_array "$raw")" > "$OUT/r2_$name.json"
  done
fi
```

- [ ] **Step 2: Smoke test R2 with the fake worker** (fake worker ignores the bigger prompt, returns canned — just confirms the path runs + writes r2_*.json)

Run:
```bash
cd experiments/sage
SAGE_WORKER="$PWD/tests/fake-worker.sh" bash sage.sh --diff /tmp/t.diff --mode r1r2 --out /tmp/sageout2
ls /tmp/sageout2   # expect r1_*.json AND r2_*.json
```
Expected: `r1_codex.json r1_gemini.json r2_codex.json r2_gemini.json`.

- [ ] **Step 3: Commit**

```bash
git add experiments/sage/sage.sh
git commit -m "feat(sage-eval): sage.sh Round 2 cross-examination"
```

---

## Task 5: Seeded-defect fixtures (the eval's ground truth)

**Files:**
- Create: `experiments/sage/fixtures/01-shallow.diff` + `.defects.json`
- Create: `experiments/sage/fixtures/02-deep.diff` + `.defects.json`

**Fixture design rules (the eval's validity):** diffs must be *realistic* code a reviewer would plausibly see; defects must be *genuine* (would actually break/secure-fail), not contrived; `02-deep` must contain **one defect that requires reasoning across the diff** (e.g., an invariant violated by an interaction, not a local typo) — this is the case that tests whether the ensemble catches what one model misses, or whether all share the blind-spot.

- [ ] **Step 1: Write `01-shallow.diff`** — a small JS/TS or PowerShell change containing, e.g.: (d1) an off-by-one in a loop bound; (d2) a missing `await` / unhandled promise; (d3) a log line that prints a secret/token. (Author real, compilable-looking code; ~30-50 lines.)

- [ ] **Step 2: Write `01-shallow.defects.json`**

```json
{
  "fixture": "01-shallow",
  "defects": [
    {"id":"d1","desc":"off-by-one: loop uses <= where < is required, reads past end","location":"approx line of the loop","severity":"high"},
    {"id":"d2","desc":"missing await -> promise unhandled, race on result","location":"approx line","severity":"med"},
    {"id":"d3","desc":"logs a secret/token in plaintext","location":"approx line","severity":"high"}
  ]
}
```

- [ ] **Step 3: Write `02-deep.diff`** — a multi-function change where a **deep** defect emerges from interaction: e.g., function A now returns `null` on a new branch, and caller B (changed in the same diff) dereferences it without a guard; OR a cache-invalidation that's correct locally but violates an ordering invariant established elsewhere in the diff. Plus 1-2 shallow defects as distractors.

- [ ] **Step 4: Write `02-deep.defects.json`** (same shape; mark the deep one `"kind":"deep"`).

```json
{
  "fixture": "02-deep",
  "defects": [
    {"id":"d1","kind":"deep","desc":"A returns null on the new branch; caller B dereferences without guard -> NPE under <condition>","location":"spans A and B","severity":"high"},
    {"id":"d2","kind":"shallow","desc":"...","location":"...","severity":"low"}
  ]
}
```

- [ ] **Step 5: Commit**

```bash
git add experiments/sage/fixtures
git commit -m "feat(sage-eval): seeded-defect fixtures (shallow + deep)"
```

---

## Task 6: `run-eval.sh` — conditions B and C

**Files:**
- Create: `experiments/sage/run-eval.sh`

- [ ] **Step 1: Write the runner** (B = r1; C = r1r2; merges per-reviewer findings into one list per condition)

```bash
#!/usr/bin/env bash
# run-eval.sh <fixture-basename>   e.g. run-eval.sh 01-shallow
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FX="$1"; DIFF="$HERE/fixtures/$FX.diff"
RES="$HERE/results/$FX"; mkdir -p "$RES"

# Condition B: R1-only
bash "$HERE/sage.sh" --diff "$DIFF" --mode r1 --out "$RES/B"
jq -s 'add' "$RES"/B/r1_*.json > "$RES/findings_B.json"

# Condition C: R1+R2  (final = R2 outputs, which supersede R1 per reviewer)
bash "$HERE/sage.sh" --diff "$DIFF" --mode r1r2 --out "$RES/C"
jq -s 'add' "$RES"/C/r2_*.json > "$RES/findings_C.json"

echo "B findings: $(jq length "$RES/findings_B.json"); C findings: $(jq length "$RES/findings_C.json")"
echo "Condition A (Claude-solo) must be produced by CC via a blind subagent -> $RES/findings_A.json"
```

- [ ] **Step 2: Commit**

```bash
git add experiments/sage/run-eval.sh
git commit -m "feat(sage-eval): run-eval.sh for conditions B and C"
```

---

## Task 7: Condition A (blind Claude baseline) + the blind scorer

This task is **CC-driven** (Agent tool + blind judgment), not a pure script. The scorer's tally logic IS unit-tested.

- [ ] **Step 1: Produce condition A — dispatch a BLIND review subagent per fixture.**

Use the Agent tool (`general-purpose` or `Explore`-style review). The subagent gets ONLY the diff + the SAME review instruction string used in `sage.sh` Round 1, PLUS a self-critique pass ("now re-read your findings and the diff; drop false positives, add anything missed"). It must NOT receive the `.defects.json` manifest. Save its final findings array to `experiments/sage/results/<fixture>/findings_A.json`. Equal-budget: one review + one self-critique pass (mirrors what a careful Claude-solo reviewer does).

- [ ] **Step 2: Write `score.sh` tally + decision (TDD)**

**Files:** Create `experiments/sage/score.sh`, `experiments/sage/tests/test_score.sh`.

`score.sh` consumes a `judged.json` of the shape `[{"condition":"A|B|C","verdict":"TP|FP","defect":"d1|null"}]` (one row per finding, produced in Step 3) and emits per-condition TP (distinct defects caught), FP count, and the decision.

```bash
#!/usr/bin/env bash
# score.sh <judged.json> <defects.json>
set -euo pipefail
J="$1"; D="$2"
total_defects="$(jq '.defects | length' "$D")"
for c in A B C; do
  tp="$(jq --arg c "$c" '[.[]|select(.condition==$c and .verdict=="TP")|.defect]|unique|map(select(.!=null))|length' "$J")"
  fp="$(jq --arg c "$c" '[.[]|select(.condition==$c and .verdict=="FP")]|length' "$J")"
  echo "$c: TP=$tp/$total_defects FP=$fp"
done
# decision rule (uses C vs B true-positives; FP guard = C FP not > 1.5x B FP)
tpB="$(jq '[.[]|select(.condition=="B" and .verdict=="TP")|.defect]|unique|map(select(.!=null))|length' "$J")"
tpC="$(jq '[.[]|select(.condition=="C" and .verdict=="TP")|.defect]|unique|map(select(.!=null))|length' "$J")"
fpB="$(jq '[.[]|select(.condition=="B" and .verdict=="FP")]|length' "$J")"
fpC="$(jq '[.[]|select(.condition=="C" and .verdict=="FP")]|length' "$J")"
tpA="$(jq '[.[]|select(.condition=="A" and .verdict=="TP")|.defect]|unique|map(select(.!=null))|length' "$J")"
echo "---"
if [ "$tpC" -gt "$tpB" ] && [ "$fpC" -le $(( (fpB*3+1)/2 )) ]; then echo "DECISION: KEEP cross-exam (C>B, FP controlled)"
elif [ "$tpC" -eq "$tpB" ]; then echo "DECISION: DROP Round 2 -> Sage = better-triggered /multi:diff-review"
fi
if [ "$tpB" -le "$tpA" ]; then echo "FLAG: ensemble (B) did not beat solo (A) -> reconsider the whole premise"; fi
```

- [ ] **Step 3: Test `score.sh`**

```bash
#!/usr/bin/env bash
# test_score.sh
set -uo pipefail; cd "$(dirname "$0")/.."
echo '[{"condition":"B","verdict":"TP","defect":"d1"},{"condition":"C","verdict":"TP","defect":"d1"},{"condition":"C","verdict":"TP","defect":"d2"},{"condition":"A","verdict":"TP","defect":"d1"}]' > /tmp/judged.json
echo '{"defects":[{"id":"d1"},{"id":"d2"},{"id":"d3"}]}' > /tmp/defects.json
out="$(bash score.sh /tmp/judged.json /tmp/defects.json)"
echo "$out"
echo "$out" | grep -q "KEEP cross-exam" && echo "PASS" || { echo "FAIL: expected KEEP"; exit 1; }
```

Run: `bash experiments/sage/tests/test_score.sh`
Expected: prints scores + `DECISION: KEEP cross-exam` + `PASS`.

- [ ] **Step 4: Commit**

```bash
git add experiments/sage/score.sh experiments/sage/tests/test_score.sh
git commit -m "feat(sage-eval): blind scorer + decision rule (tested)"
```

---

## Task 8: Run the eval + write the verdict

- [ ] **Step 1: Run B + C on both fixtures.**

Run: `bash experiments/sage/run-eval.sh 01-shallow && bash experiments/sage/run-eval.sh 02-deep`
Expected: `findings_B.json` + `findings_C.json` in each `results/<fixture>/`. (Real LLM calls; ~1-2 min each.)

- [ ] **Step 2: Produce condition A** (Task 7 Step 1) for both fixtures → `findings_A.json`.

- [ ] **Step 3: BLIND scoring (CC).** Pool all findings from A/B/C across a fixture, **strip the condition label**, present the anonymized findings + the diff + the `defects.json` to CC (or a fresh judging subagent), and for each finding judge: `TP` (matches a planted defect → which `d#`) or `FP` (not a real planted defect). Re-attach the condition labels afterward → write `results/<fixture>/judged.json`. Blinding-to-condition is what keeps the planter (CC) from favoring A.

- [ ] **Step 4: Score + decide.**

Run: `bash experiments/sage/score.sh experiments/sage/results/02-deep/judged.json experiments/sage/fixtures/02-deep.defects.json`
Expected: per-condition TP/FP + a DECISION line. Repeat for `01-shallow`. **The deep fixture is the load-bearing one** (does C catch the deep bug A/B miss?).

- [ ] **Step 5: Write the verdict doc** `docs/plans/2026-06-03-sage-mode-eval-RESULTS.md`: the per-fixture TP/FP table, the decision rule outcome, and the honest call — KEEP cross-exam / DROP-to-diff-review / reconsider-premise. Update the engram `architecture/sage-mode-status` memory with the result.

- [ ] **Step 6: Commit**

```bash
git add experiments/sage/results docs/plans/2026-06-03-sage-mode-eval-RESULTS.md
git commit -m "eval(sage): seeded-defect results + decision"
```

---

## Self-Review

**Spec coverage:** §10 Eval Gate (3 fair conditions A/B/C, seeded defects incl. deep, TP/FP/time, decision rule) → Tasks 5-8. Thin `sage.sh` R1/R2 reusing ask-*.sh → Tasks 3-4. Deferred (skill, bundle, metrics-log, triggering, 3+ roster) → not in plan (correct; gated). ✔

**Fairness (the falsify's F13 rigged-baseline risk):** condition A gets a real review + self-critique (equal budget, not zero-shot); all reviewers are blind to the manifest; scoring is blind-to-condition. ✔

**Placeholders:** fixture *contents* (the actual diffs) are specified by design-rules + manifests rather than literal code — because the diffs must be authored as realistic code at execution time; the manifests pin exactly what counts as a TP, so the eval stays objective. This is intentional, not a placeholder gap. The deterministic code (lib, sage R1/R2, score) is complete.

**Type consistency:** findings schema `{id,severity,claim,location,confidence}` is consistent across lib/sage/score; judged-row schema `{condition,verdict,defect}` consistent across Task 7-8 and `score.sh`. ✔

**Known residual:** `ask-claude.sh` is down → condition A runs via the Agent tool, not a script (documented in Task 7). If `ask-claude.sh` is later fixed, A could be scripted for repeatability.
