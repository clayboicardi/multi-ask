#!/usr/bin/env bash
# lib_sage.sh — pure helpers for the Sage Mode eval prototype. No LLM calls here.
# A "finding": {"id","severity":"high|med|low","claim","location","confidence":"high|med|low"}
# A reviewer's output is a JSON ARRAY of findings. Models are told to emit ONLY that array.
set -euo pipefail

# sage_extract_json_array <raw_model_stdout> -> prints the first top-level JSON array, or '[]'.
# Uses python's JSONDecoder.raw_decode from the first '[' — a real parser, so brackets inside
# string values don't break it (the awk approach in the plan did). Tolerates prose + ``` fences.
sage_extract_json_array() {
  printf '%s' "$1" | python -c '
import sys, json, re
s = re.sub(r"```json|```", "", sys.stdin.read())
i = s.find("[")
if i < 0:
    print("[]")
else:
    try:
        obj, _ = json.JSONDecoder().raw_decode(s[i:])
        print(json.dumps(obj) if isinstance(obj, list) else "[]")
    except Exception:
        print("[]")
'
}

# sage_validate_findings <json> -> normalized array if valid, else '[]' (never errors the caller).
sage_validate_findings() {
  local j="$1"
  if printf '%s' "$j" | jq -e 'type=="array" and all(.[]; type=="object" and has("claim"))' >/dev/null 2>&1; then
    printf '%s' "$j" | jq -c '[.[] | {
      id:        (.id // ("f" + (.claim | @base64)[0:6])),
      severity:  (.severity // "med"),
      claim:     .claim,
      location:  (.location // "unspecified"),
      confidence:(.confidence // "med")
    }]'
  else
    printf '[]'
  fi
}
