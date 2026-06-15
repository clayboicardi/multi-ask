#!/usr/bin/env bash
# ask-ollama.sh — Headless Ollama CLI wrapper for local LLM calls
# Privacy/local fallback layer. Default model qwen3:14b.
# Honors a common local-model size cap (set in your CLAUDE.md if you use one):
# avoid >15B combined params across simultaneous models.
#
# Usage:
#   ask-ollama.sh "Your prompt here"
#   ask-ollama.sh -m qwen3:8b "Lighter task"
#   ask-ollama.sh -m qwen3:14b "Full power"
#   ask-ollama.sh -f prompt.txt
#   echo "piped prompt" | ask-ollama.sh
#
# Environment:
#   OLLAMA_MODEL      — Default model (default: qwen3:14b)
#   OLLAMA_TIMEOUT    — Override timeout (default: 300 — local is slower)
#   OLLAMA_LOG        — Override log file path
#   OLLAMA_HOST       — Ollama host (default: http://localhost:11434)

set -euo pipefail

# ── Configuration ──────────────────────────────────────────────────
LOG_FILE="${OLLAMA_LOG:-$HOME/agent/logs/ollama-calls.log}"
LOG_DIR="$(dirname "$LOG_FILE")"
DEFAULT_TIMEOUT="${OLLAMA_TIMEOUT:-300}"
DEFAULT_MODEL="${OLLAMA_MODEL:-qwen3:14b}"
OLLAMA_BIN="ollama"

# ── Argument Parsing ──────────────────────────────────────────────
MODEL="$DEFAULT_MODEL"
TIMEOUT="$DEFAULT_TIMEOUT"
PROMPT_FILE=""
PROMPT=""

usage() {
    cat <<'EOF'
Usage: ask-ollama.sh [OPTIONS] [PROMPT]

Options:
  -m MODEL     Model override (default: $OLLAMA_MODEL or qwen3:14b)
  -t SECONDS   Timeout in seconds (default: 300)
  -f FILE      Read prompt from file instead of argument
  -h           Show this help

Prompt can also be piped via stdin.

Environment:
  OLLAMA_MODEL     Default model
  OLLAMA_TIMEOUT   Override timeout
  OLLAMA_LOG       Override log file path
  OLLAMA_HOST      Ollama host URL

Constraint: avoid >15B combined params across simultaneous models (a common local-model size cap; set in your CLAUDE.md if you use one).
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
if ! command -v "$OLLAMA_BIN" >/dev/null 2>&1; then
    echo "ERROR: ollama CLI not found in PATH" >&2
    exit 2
fi

# Check ollama daemon is reachable. OLLAMA_HOST may be bare host:port (no scheme)
# if your env sets a bare host:port (e.g. OLLAMA_HOST=0.0.0.0:11434); always probe via localhost.
OLLAMA_PROBE_URL="http://localhost:11434"
if [[ "${OLLAMA_HOST:-}" =~ ^https?:// ]]; then
    OLLAMA_PROBE_URL="$OLLAMA_HOST"
fi
if ! curl -fsS --connect-timeout 2 "$OLLAMA_PROBE_URL/api/tags" >/dev/null 2>&1; then
    echo "ERROR: ollama daemon not reachable at $OLLAMA_PROBE_URL" >&2
    exit 3
fi

# Check model exists locally
if ! "$OLLAMA_BIN" list 2>/dev/null | grep -q "^${MODEL%%:*}"; then
    echo "WARN: model '$MODEL' not in 'ollama list' — will attempt anyway" >&2
fi

# ── Logging setup ─────────────────────────────────────────────────
mkdir -p "$LOG_DIR"
PROMPT_HASH="$(echo -n "$PROMPT" | sha1sum | cut -c1-8 2>/dev/null || echo "no-sha1")"
PROMPT_LEN="${#PROMPT}"

log() {
    echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] $*" >> "$LOG_FILE"
}

log "START model=$MODEL timeout=${TIMEOUT}s prompt_len=$PROMPT_LEN prompt_hash=$PROMPT_HASH"

# ── Execute ────────────────────────────────────────────────────────
START_EPOCH="$(date +%s)"

# Use HTTP /api/generate directly — avoids `ollama run` TUI cursor escapes
# and gives clean response text. stream:false returns single JSON envelope.
# think:false disables thinking-model traces for cleaner output.
PAYLOAD="$(jq -nc \
    --arg model "$MODEL" \
    --arg prompt "$PROMPT" \
    '{model:$model, prompt:$prompt, stream:false, think:false}')"

if RAW="$(timeout "$TIMEOUT" curl -fsS "$OLLAMA_PROBE_URL/api/generate" \
    -H 'Content-Type: application/json' \
    -d "$PAYLOAD" 2>&1)"; then
    EXIT_CODE=0
    OUTPUT="$(echo "$RAW" | jq -r '.response // empty' 2>/dev/null)"
    if [[ -z "$OUTPUT" ]]; then
        # Fallback: print whatever came back (likely an error envelope)
        OUTPUT="$RAW"
        EXIT_CODE=4
    fi
else
    EXIT_CODE=$?
    OUTPUT="$RAW"
fi

END_EPOCH="$(date +%s)"
DURATION=$((END_EPOCH - START_EPOCH))

log "END exit=$EXIT_CODE duration=${DURATION}s response_len=${#OUTPUT}"

if [[ $EXIT_CODE -ne 0 ]]; then
    echo "ERROR: ollama run failed (exit=$EXIT_CODE, duration=${DURATION}s)" >&2
    echo "$OUTPUT" >&2
    exit $EXIT_CODE
fi

echo "$OUTPUT"
