#!/usr/bin/env bash
# test_lib.sh — hand-rolled assertions (no bats dependency).
set -uo pipefail
cd "$(dirname "$0")/.."
source ./lib_sage.sh
pass=0; fail=0
chk(){ if [ "$2" = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; echo "  exp: $3"; echo "  got: $2"; fi; }

# 1. extracts a fenced array out of prose
raw='Here are findings:
```json
[{"claim":"bug A","location":"a.js:1"}]
```
done.'
chk "fenced array" "$(sage_extract_json_array "$raw" | jq -c .)" '[{"claim":"bug A","location":"a.js:1"}]'

# 2. prose with no array -> []
chk "no array" "$(sage_extract_json_array 'I found nothing actionable.' | jq -c .)" '[]'

# 3. brackets INSIDE a string value must not break extraction (the awk approach failed this)
raw2='[{"claim":"array index a[i] wrong","location":"z.js:7"}] trailing junk'
chk "brackets-in-string" "$(sage_extract_json_array "$raw2" | jq -c '.[0].claim')" '"array index a[i] wrong"'

# 4. validate fills defaults
chk "validate defaults" "$(sage_validate_findings '[{"claim":"x"}]' | jq -c '.[0].severity')" '"med"'

# 5. invalid -> []
chk "invalid -> empty" "$(sage_validate_findings '{"not":"array"}')" '[]'

echo "PASS=$pass FAIL=$fail"; [ "$fail" -eq 0 ]
