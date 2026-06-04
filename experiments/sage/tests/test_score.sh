#!/usr/bin/env bash
# test_score.sh — assert score.sh tally + decision rule.
set -uo pipefail; cd "$(dirname "$0")/.."
pass=0; fail=0
chk(){ if echo "$2" | grep -q "$3"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1 (want /$3/)"; echo "$2"; fi; }
echo '{"defects":[{"id":"d1"},{"id":"d2"},{"id":"d3"}]}' > /tmp/defs.json

# Case 1: C catches 2 distinct defects, B catches 1, FP controlled -> KEEP
echo '[{"condition":"B","verdict":"TP","defect":"d1"},
       {"condition":"C","verdict":"TP","defect":"d1"},
       {"condition":"C","verdict":"TP","defect":"d2"},
       {"condition":"A","verdict":"TP","defect":"d1"}]' > /tmp/j1.json
out="$(bash score.sh /tmp/j1.json /tmp/defs.json)"; chk "keep" "$out" "KEEP cross-exam"

# Case 2: C == B -> DROP
echo '[{"condition":"B","verdict":"TP","defect":"d1"},
       {"condition":"C","verdict":"TP","defect":"d1"},
       {"condition":"A","verdict":"TP","defect":"d2"}]' > /tmp/j2.json
out="$(bash score.sh /tmp/j2.json /tmp/defs.json)"; chk "drop" "$out" "DROP Round 2"

# Case 3: ensemble B(0) <= solo A(2) -> FLAG
echo '[{"condition":"A","verdict":"TP","defect":"d1"},
       {"condition":"A","verdict":"TP","defect":"d2"}]' > /tmp/j3.json
out="$(bash score.sh /tmp/j3.json /tmp/defs.json)"; chk "flag premise" "$out" "did NOT beat solo"

# Case 4: distinct-defect dedup — C flags d1 twice = still TP=1
echo '[{"condition":"C","verdict":"TP","defect":"d1"},
       {"condition":"C","verdict":"TP","defect":"d1"},
       {"condition":"B","verdict":"TP","defect":"d1"}]' > /tmp/j4.json
out="$(bash score.sh /tmp/j4.json /tmp/defs.json)"; chk "dedup" "$out" "C: TP=1/3"

echo "PASS=$pass FAIL=$fail"; [ "$fail" -eq 0 ]
