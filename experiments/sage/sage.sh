#!/usr/bin/env bash
# sage.sh --diff <file> --mode r1|r1r2 --roster codex,gemini --out <dir>
# Thin orchestrator for the Sage Mode eval. Round 1 = independent adversarial review;
# Round 2 = bounded cross-examination. Reuses ask-<name>.sh. No daemon.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; source "$HERE/lib_sage.sh"
SCRIPTS="${SAGE_SCRIPTS:-$HOME/.claude/scripts}"
WORKER="${SAGE_WORKER:-}"   # set to fake-worker.sh path in tests (bypasses LLM)

DIFF=""; MODE="r1"; ROSTER="codex,gemini"; OUT=""
while [ $# -gt 0 ]; do case "$1" in
  --diff) DIFF="$2"; shift 2;; --mode) MODE="$2"; shift 2;;
  --roster) ROSTER="$2"; shift 2;; --out) OUT="$2"; shift 2;;
  *) echo "unknown arg $1" >&2; exit 2;; esac; done
[ -f "$DIFF" ] || { echo "diff not found: $DIFF" >&2; exit 2; }
mkdir -p "$OUT"

REVIEW_INSTRUCTION='You are an adversarial code reviewer. Review the diff below for genuine DEFECTS (bugs, security holes, logic errors, missing error/edge handling). Output ONLY a JSON array of findings, each: {"id","severity":"high|med|low","claim","location":"path:line or design","confidence":"high|med|low"}. Cite a concrete location/quote where possible; design-level findings may use "design". If you find nothing real, output []. Do NOT invent issues to seem thorough — false positives count against you.'

call_reviewer() { # <name> <prompt> -> raw stdout
  local name="$1" prompt="$2"
  if [ -n "$WORKER" ]; then "$WORKER" "$name"; return; fi
  printf '%s' "$prompt" | bash "$SCRIPTS/ask-$name.sh"
}

IFS=',' read -r -a NAMES <<< "$ROSTER"
DIFF_TEXT="$(cat "$DIFF")"

# ── Round 1: independent review ──────────────────────────────────────────────
for name in "${NAMES[@]}"; do
  prompt="$REVIEW_INSTRUCTION

DIFF:
$DIFF_TEXT"
  raw="$(call_reviewer "$name" "$prompt")"
  sage_validate_findings "$(sage_extract_json_array "$raw")" > "$OUT/r1_$name.json"
  echo "R1 $name: $(jq length "$OUT/r1_$name.json") findings"
done

# ── Round 2: bounded cross-examination ───────────────────────────────────────
if [ "$MODE" = "r1r2" ]; then
  R1_VIEW=""
  for name in "${NAMES[@]}"; do
    R1_VIEW="$R1_VIEW
[$name R1 findings]: $(cat "$OUT/r1_$name.json")"
  done
  XEXAM_INSTRUCTION='Below are ALL reviewers'"'"' Round-1 findings on the same diff (including yours). Take ONE pass: for each finding from OTHER reviewers, if you AGREE only after independently re-checking the diff yourself, confirm it; if you DISAGREE, rebut with a concrete reason; if it makes you newly notice a real defect, add it. Do NOT agree merely because another model said so. Output ONLY a JSON array of your FINAL findings (same schema), each ALSO tagged {"verdict":"keep|confirm-other|rebut|new","ref":"id of the other finding if applicable"}.'
  for name in "${NAMES[@]}"; do
    prompt="$XEXAM_INSTRUCTION

DIFF:
$DIFF_TEXT

ALL ROUND-1 FINDINGS:$R1_VIEW

YOUR ROUND-1 FINDINGS: $(cat "$OUT/r1_$name.json")"
    raw="$(call_reviewer "$name" "$prompt")"
    sage_validate_findings "$(sage_extract_json_array "$raw")" > "$OUT/r2_$name.json"
    echo "R2 $name: $(jq length "$OUT/r2_$name.json") findings"
  done
fi
