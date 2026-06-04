#!/usr/bin/env bash
# fake-worker.sh — emits a canned findings array; simulates a reviewer with no LLM call.
# Usage: fake-worker.sh <name>   (name selects a canned payload). Ignores the prompt on stdin.
cat >/dev/null 2>&1 || true
case "${1:-}" in
  codex)  printf '[{"id":"f1","severity":"high","claim":"off-by-one in loop bound","location":"x.js:10","confidence":"high"}]' ;;
  gemini) printf '[{"id":"f1","severity":"med","claim":"missing null check","location":"x.js:4","confidence":"med"}]' ;;
  *)      printf '[]' ;;
esac
