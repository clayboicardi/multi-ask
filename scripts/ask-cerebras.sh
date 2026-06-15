#!/usr/bin/env bash
# ask-cerebras.sh — Headless Cerebras API wrapper (OpenAI-compatible chat completions)
# Free, fast, architecturally-independent extra voice. Opt-in: NOT in the default fan.
# Default model zai-glm-4.7. Requires CEREBRAS_API_KEY.
#
# Usage:
#   ask-cerebras.sh "Your prompt here"
#   ask-cerebras.sh -m zai-glm-4.7 "Pin a model"
#   ask-cerebras.sh -f prompt.txt
#   echo "piped prompt" | ask-cerebras.sh
#
# Environment:
#   CEREBRAS_API_KEY  — API key (required)
#   CEREBRAS_MODEL    — Default model (default: zai-glm-4.7)
#   CEREBRAS_TIMEOUT  — Override timeout (seconds, default: 180)
#   CEREBRAS_LOG      — Override log file path
#   CEREBRAS_API_URL  — Override API endpoint (default: Cerebras chat-completions)

set -euo pipefail

# ── Configuration ──────────────────────────────────────────────────
LOG_FILE="${CEREBRAS_LOG:-$HOME/agent/logs/cerebras-calls.log}"
LOG_DIR="$(dirname "$LOG_FILE")"
DEFAULT_TIMEOUT="${CEREBRAS_TIMEOUT:-180}"
DEFAULT_MODEL="${CEREBRAS_MODEL:-zai-glm-4.7}"
API_URL="${CEREBRAS_API_URL:-https://api.cerebras.ai/v1/chat/completions}"

# ── Argument Parsing ──────────────────────────────────────────────
MODEL="$DEFAULT_MODEL"
TIMEOUT="$DEFAULT_TIMEOUT"
PROMPT_FILE=""
PROMPT=""

usage() {
    cat <<'EOF'
Usage: ask-cerebras.sh [OPTIONS] [PROMPT]

Options:
  -m MODEL     Model override (default: $CEREBRAS_MODEL or zai-glm-4.7)
  -t SECONDS   Timeout in seconds (default: 180)
  -f FILE      Read prompt from file instead of argument
  -h           Show this help

Prompt can also be piped via stdin.

Environment:
  CEREBRAS_API_KEY  API key (required)
  CEREBRAS_MODEL    Default model
  CEREBRAS_TIMEOUT  Override timeout
  CEREBRAS_LOG      Override log file path
  CEREBRAS_API_URL  Override API endpoint
EOF
    exit 0
}

while getopts "m:t:f:h" opt; do
    case $opt in
        m) MODEL="$OPTARG" ;;
        t) TIMEOUT="$OPTARG" ;;
        f) PROMPT_FILE="$OPTARG" ;;
        h) usage ;;
        *) echo "ERROR: Unknown option -$OPTARG" >&2; exit 1 ;;
    esac
done
shift $((OPTIND - 1))

# ── Prompt Resolution ─────────────────────────────────────────────
if [[ -n "$PROMPT_FILE" ]]; then
    if [[ ! -f "$PROMPT_FILE" ]]; then
        echo "ERROR: Prompt file not found: $PROMPT_FILE" >&2
        exit 1
    fi
    PROMPT="$(cat "$PROMPT_FILE")"
elif [[ $# -gt 0 ]]; then
    PROMPT="$*"
elif [[ ! -t 0 ]]; then
    PROMPT="$(cat)"
else
    echo "ERROR: No prompt provided. Use -h for help." >&2
    exit 1
fi

if [[ -z "$PROMPT" ]]; then
    echo "ERROR: Empty prompt" >&2
    exit 1
fi

# ── Pre-flight checks ─────────────────────────────────────────────
if ! command -v curl >/dev/null 2>&1; then
    echo "ERROR: curl not found in PATH" >&2
    exit 2
fi
if ! command -v jq >/dev/null 2>&1; then
    echo "ERROR: jq not found in PATH" >&2
    exit 2
fi
if [[ -z "${CEREBRAS_API_KEY:-}" ]]; then
    echo "ERROR: CEREBRAS_API_KEY not set (required for the cerebras provider)" >&2
    exit 3
fi

# ── Logging setup ─────────────────────────────────────────────────
mkdir -p "$LOG_DIR"
PROMPT_HASH="$( (printf '%s' "$PROMPT" | { sha1sum 2>/dev/null || shasum 2>/dev/null; } | cut -c1-8) 2>/dev/null || echo "no-sha1")"
PROMPT_LEN="${#PROMPT}"

log() {
    echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] $*" >> "$LOG_FILE"
}

log "START model=$MODEL timeout=${TIMEOUT}s prompt_len=$PROMPT_LEN prompt_hash=$PROMPT_HASH"

# ── Execute ────────────────────────────────────────────────────────
START_EPOCH="$(date +%s)"

# OpenAI-compatible chat-completions request. jq builds the JSON body
# (handles quoting/escaping); stream:false returns a single JSON envelope.
# The body and bearer token go in 0600 temp files: the payload file keeps a
# large prompt off argv (ARG_MAX) and the header file keeps the API key out of
# the process list. `curl --max-time` avoids depending on the `timeout` binary
# (absent by default on macOS). Cleaned up on exit.
TMP_BASE="${TMPDIR:-/tmp}"
# Register the cleanup trap BEFORE creating any temp file, so that a mktemp
# failure on the 2nd or 3rd file (under set -e) still removes the ones already
# created instead of orphaning them.
PAYLOAD_FILE=""; HEADER_FILE=""; RESP_FILE=""
trap 'rm -f "$PAYLOAD_FILE" "$HEADER_FILE" "$RESP_FILE"' EXIT
PAYLOAD_FILE="$(mktemp "$TMP_BASE/cerebras-payload-XXXXXX")"
HEADER_FILE="$(mktemp "$TMP_BASE/cerebras-header-XXXXXX")"
RESP_FILE="$(mktemp "$TMP_BASE/cerebras-resp-XXXXXX")"
chmod 600 "$PAYLOAD_FILE" "$HEADER_FILE" "$RESP_FILE"

jq -nc \
    --arg model "$MODEL" \
    --arg prompt "$PROMPT" \
    '{model:$model, messages:[{role:"user", content:$prompt}], stream:false}' > "$PAYLOAD_FILE"
printf 'Authorization: Bearer %s\n' "$CEREBRAS_API_KEY" > "$HEADER_FILE"

# Capture the HTTP status so API error bodies (400/401/429) are surfaced
# instead of swallowed by curl -f.
HTTP_CODE="$(curl -sS --max-time "$TIMEOUT" -o "$RESP_FILE" -w '%{http_code}' "$API_URL" \
    -H @"$HEADER_FILE" \
    -H 'Content-Type: application/json' \
    -d @"$PAYLOAD_FILE" 2>/dev/null)" || HTTP_CODE="000"

if [[ "$HTTP_CODE" == "200" ]]; then
    EXIT_CODE=0
    OUTPUT="$(jq -r '.choices[0].message.content // empty' < "$RESP_FILE" 2>/dev/null || true)"
    if [[ -z "$OUTPUT" ]]; then
        # 200 but no parseable content — surface the raw envelope for triage.
        OUTPUT="$(cat "$RESP_FILE")"
        EXIT_CODE=4
    fi
else
    EXIT_CODE=3
    OUTPUT="$(cat "$RESP_FILE")"
    [[ -z "$OUTPUT" ]] && OUTPUT="HTTP $HTTP_CODE (no response body; e.g. timeout or connection failure)"
fi

END_EPOCH="$(date +%s)"
DURATION=$((END_EPOCH - START_EPOCH))

log "END exit=$EXIT_CODE duration=${DURATION}s response_len=${#OUTPUT}"

if [[ $EXIT_CODE -ne 0 ]]; then
    echo "ERROR: cerebras request failed (exit=$EXIT_CODE, duration=${DURATION}s)" >&2
    echo "$OUTPUT" >&2
    exit "$EXIT_CODE"
fi

echo "$OUTPUT"
