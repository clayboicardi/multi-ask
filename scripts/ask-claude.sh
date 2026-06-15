#!/usr/bin/env bash
# ask-claude.sh — Headless Claude CLI wrapper for synthesis & cross-model calls
# Uses OAuth via Claude Max subscription (~/.claude/) — no API key required
# Subprocess: claude -p, fresh session per call, does NOT use --bare
# (CLAUDE_OAUTH_NO_BARE=1 set globally because --bare breaks OAuth chains;
# renamed from OCTOPUS_DISABLE_BARE post octo deprecation 2026-05-23 —
# functional purpose is system-wide, NOT octo-legacy despite original name)
#
# Usage:
#   ask-claude.sh "Your prompt here"
#   ask-claude.sh -m claude-sonnet-4-6 "Quick check"      # smaller model
#   ask-claude.sh -m claude-opus-4-8[1m] "Synthesis task" # default
#   ask-claude.sh -f prompt.txt
#   ask-claude.sh -t 300 "Long synthesis"
#   echo "piped prompt" | ask-claude.sh
#
# Environment:
#   CLAUDE_SYNTHESIS_MODEL   — Default model (canonical pin, default claude-opus-4-8[1m])
#   CLAUDE_TIMEOUT           — Override timeout (default: 240s — synthesis is longer)
#   CLAUDE_LOG               — Override log file path
#   CLAUDE_FALLBACK_MODEL    — Auto-fallback if primary overloaded

set -euo pipefail

# ── Configuration ──────────────────────────────────────────────────
LOG_FILE="${CLAUDE_LOG:-$HOME/agent/logs/claude-calls.log}"
LOG_DIR="$(dirname "$LOG_FILE")"
DEFAULT_TIMEOUT="${CLAUDE_TIMEOUT:-240}"
DEFAULT_MODEL="${CLAUDE_SYNTHESIS_MODEL:-claude-opus-4-8[1m]}"
FALLBACK_MODEL="${CLAUDE_FALLBACK_MODEL:-claude-sonnet-4-6}"
CLAUDE_BIN="claude"

# ── Argument Parsing ──────────────────────────────────────────────
MODEL="$DEFAULT_MODEL"
TIMEOUT="$DEFAULT_TIMEOUT"
PROMPT_FILE=""
PROMPT=""
USE_FALLBACK="true"

usage() {
    cat <<'EOF'
Usage: ask-claude.sh [OPTIONS] [PROMPT]

Options:
  -m MODEL     Model override (default: $CLAUDE_SYNTHESIS_MODEL or claude-opus-4-8[1m])
  -t SECONDS   Timeout in seconds (default: 240)
  -f FILE      Read prompt from file instead of argument
  -F           Disable fallback model (fail hard on overload)
  -h           Show this help

Prompt can also be piped via stdin.

Environment:
  CLAUDE_SYNTHESIS_MODEL   Canonical model pin (quarterly review)
  CLAUDE_FALLBACK_MODEL    Fallback model (default claude-sonnet-4-6)
  CLAUDE_TIMEOUT           Override timeout
  CLAUDE_LOG               Override log file path
EOF
    exit 0
}

while getopts "m:t:f:Fh" opt; do
    case $opt in
        m) MODEL="$OPTARG" ;;
        t) TIMEOUT="$OPTARG" ;;
        f) PROMPT_FILE="$OPTARG" ;;
        F) USE_FALLBACK="false" ;;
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
if ! command -v "$CLAUDE_BIN" >/dev/null 2>&1; then
    echo "ERROR: claude CLI not found in PATH" >&2
    exit 2
fi

# ── Logging setup ─────────────────────────────────────────────────
mkdir -p "$LOG_DIR"
PROMPT_HASH="$(echo -n "$PROMPT" | sha1sum | cut -c1-8 2>/dev/null || echo "no-sha1")"
PROMPT_LEN="${#PROMPT}"

log() {
    echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] $*" >> "$LOG_FILE"
}

log "START model=$MODEL timeout=${TIMEOUT}s fallback=$USE_FALLBACK prompt_len=$PROMPT_LEN prompt_hash=$PROMPT_HASH"

# ── Execute ────────────────────────────────────────────────────────
START_EPOCH="$(date +%s)"

# Build args. --print is the headless flag. --model pins the model.
# --fallback-model only works with --print and only on overload (graceful degradation).
CLAUDE_ARGS=( -p --model "$MODEL" )
if [[ "$USE_FALLBACK" == "true" ]]; then
    CLAUDE_ARGS+=( --fallback-model "$FALLBACK_MODEL" )
fi

# Prompt via stdin (avoid arg-length issues for long synthesis prompts)
if OUTPUT="$(echo "$PROMPT" | timeout "$TIMEOUT" "$CLAUDE_BIN" "${CLAUDE_ARGS[@]}" 2>&1)"; then
    EXIT_CODE=0
else
    EXIT_CODE=$?
fi

END_EPOCH="$(date +%s)"
DURATION=$((END_EPOCH - START_EPOCH))

log "END exit=$EXIT_CODE duration=${DURATION}s response_len=${#OUTPUT}"

if [[ $EXIT_CODE -ne 0 ]]; then
    echo "ERROR: claude -p failed (exit=$EXIT_CODE, duration=${DURATION}s)" >&2
    echo "$OUTPUT" >&2
    exit $EXIT_CODE
fi

echo "$OUTPUT"
