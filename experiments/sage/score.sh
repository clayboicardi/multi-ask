#!/usr/bin/env bash
# score.sh <judged.json> <defects.json>
# judged.json rows: [{"condition":"A|B|C","verdict":"TP|FP","defect":"d1"|null}, ...]
# TP per condition = DISTINCT planted defects caught (dedup by defect id). FP = false-positive count.
set -euo pipefail
J="${1:?judged.json}"; D="${2:?defects.json}"
total="$(jq '.defects | length' "$D")"
tp(){ jq --arg c "$1" '[.[]|select(.condition==$c and .verdict=="TP")|.defect]|map(select(.!=null))|unique|length' "$J"; }
fp(){ jq --arg c "$1" '[.[]|select(.condition==$c and .verdict=="FP")]|length' "$J"; }

for c in A B C; do echo "$c: TP=$(tp "$c")/$total  FP=$(fp "$c")"; done
echo "---"
tpA="$(tp A)"; tpB="$(tp B)"; tpC="$(tp C)"; fpB="$(fp B)"; fpC="$(fp C)"
# FP guard: C's false positives must not exceed ~1.5x B's (rounded up) to "earn" the extra round.
fpcap="$(( (fpB*3 + 1) / 2 ))"
if [ "$tpC" -gt "$tpB" ] && [ "$fpC" -le "$fpcap" ]; then
  echo "DECISION: KEEP cross-exam  (C TP=$tpC > B TP=$tpB, FP $fpC <= cap $fpcap)"
elif [ "$tpC" -eq "$tpB" ]; then
  echo "DECISION: DROP Round 2 -> Sage = better-triggered /multi:diff-review  (C TP == B TP)"
else
  echo "DECISION: cross-exam REGRESSED or FP-blowup (C TP=$tpC, B TP=$tpB, FP $fpC vs cap $fpcap) -> drop/redesign"
fi
[ "$tpB" -le "$tpA" ] && echo "FLAG: ensemble (B TP=$tpB) did NOT beat solo (A TP=$tpA) -> reconsider the whole premise"
exit 0
