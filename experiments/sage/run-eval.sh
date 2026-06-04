#!/usr/bin/env bash
# run-eval.sh <fixture-basename>   e.g. run-eval.sh 01-shallow
# Runs conditions B (R1-only) and C (R1+R2) via sage.sh. Condition A (Claude-solo)
# is produced separately by CC via a blind subagent -> results/<fx>/findings_A.json.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FX="${1:?usage: run-eval.sh <fixture-basename>}"
DIFF="$HERE/fixtures/$FX.diff"
[ -f "$DIFF" ] || { echo "no fixture $DIFF" >&2; exit 2; }
RES="$HERE/results/$FX"; mkdir -p "$RES"

echo "### Condition B (R1-only) ###"
bash "$HERE/sage.sh" --diff "$DIFF" --mode r1 --out "$RES/B"
jq -s 'add' "$RES"/B/r1_*.json > "$RES/findings_B.json"

echo "### Condition C (R1+R2) ###"
bash "$HERE/sage.sh" --diff "$DIFF" --mode r1r2 --out "$RES/C"
jq -s 'add' "$RES"/C/r2_*.json > "$RES/findings_C.json"

echo "---"
echo "B: $(jq length "$RES/findings_B.json") findings -> $RES/findings_B.json"
echo "C: $(jq length "$RES/findings_C.json") findings -> $RES/findings_C.json"
echo "Condition A (Claude-solo+self-critique): CC produces $RES/findings_A.json via a blind subagent."
