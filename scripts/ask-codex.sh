#!/usr/bin/env bash
# ask-codex.sh — Headless Codex CLI wrapper for Claude Code sessions
# Uses ChatGPT Pro OAuth auth via ~/.codex/auth.json (auth_mode=chatgpt)
# Stateless: fresh codex exec per call; respects CODEX_MODEL pin (legacy: OCTOPUS_CODEX_MODEL)
#
# Usage:
#   ask-codex.sh "Your prompt here"
#   ask-codex.sh -m gpt-5.5 "Pin a specific model"
#   ask-codex.sh -f prompt.txt              # Read prompt from file
#   ask-codex.sh -t 240 "Long task"
#   echo "piped prompt" | ask-codex.sh
#
# Environment:
#   CODEX_TIMEOUT          — Override default timeout (seconds, default: 180)
#   CODEX_MODEL            — Model pin (preferred)
#   OCTOPUS_CODEX_MODEL    — Legacy fallback (deprecated; rename to CODEX_MODEL)
#   CODEX_LOG              — Override log file path
#   CODEX_SANDBOX          — Sandbox mode (default: read-only)

set -euo pipefail

# ── Configuration ──────────────────────────────────────────────────
LOG_FILE="${CODEX_LOG:-$HOME/agent/logs/codex-calls.log}"
LOG_DIR="$(dirname "$LOG_FILE")"
DEFAULT_TIMEOUT="${CODEX_TIMEOUT:-180}"
DEFAULT_MODEL="${CODEX_MODEL:-${OCTOPUS_CODEX_MODEL:-gpt-5.5}}"
DEFAULT_SANDBOX="${CODEX_SANDBOX:-read-only}"
CODEX_BIN="codex"

# ── Argument Parsing ──────────────────────────────────────────────
MODEL="$DEFAULT_MODEL"
TIMEOUT="$DEFAULT_TIMEOUT"
SANDBOX="$DEFAULT_SANDBOX"
PROMPT_FILE=""
PROMPT=""

usage() {
    cat <<'EOF'
Usage: ask-codex.sh [OPTIONS] [PROMPT]

Options:
  -m MODEL     Model override (default: $CODEX_MODEL or gpt-5.5)
  -t SECONDS   Timeout in seconds (default: 180)
  -s SANDBOX   Sandbox mode: read-only|workspace-write|danger-full-access (default: read-only)
  -f FILE      Read prompt from file instead of argument
  -h           Show this help

Prompt can also be piped via stdin.

Environment:
  CODEX_MODEL          Canonical model pin (preferred)
  OCTOPUS_CODEX_MODEL  Legacy fallback (deprecated)
  CODEX_TIMEOUT        Override timeout
  CODEX_SANDBOX        Override sandbox
  CODEX_LOG            Override log file path
EOF
    exit 0
}

while getopts "m:t:s:f:h" opt; do
    case $opt in
        m) MODEL="$OPTARG" ;;
        t) TIMEOUT="$OPTARG" ;;
        s) SANDBOX="$OPTARG" ;;
        f) PROMPT_FILE="$OPTARG" ;;
        h) usage ;;
        *) echo "ERROR: Unknown option -$OPTARG" >&2; exit 1 ;;
    esac
done
shift $((OPTIND - 1))

# ── Prompt Resolution ─────────────────────────────────────────────
# Priority: -f file > positional args > stdin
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
if ! command -v "$CODEX_BIN" >/dev/null 2>&1; then
    echo "ERROR: codex CLI not found in PATH" >&2
    exit 2
fi

if [[ ! -f "$HOME/.codex/auth.json" ]] && [[ -z "${OPENAI_API_KEY:-}" ]]; then
    echo "ERROR: No codex auth (need ~/.codex/auth.json or OPENAI_API_KEY)" >&2
    exit 3
fi

# ── Logging setup ─────────────────────────────────────────────────
mkdir -p "$LOG_DIR"
TS_START="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
PROMPT_HASH="$(echo -n "$PROMPT" | sha1sum | cut -c1-8 2>/dev/null || echo "no-sha1")"
PROMPT_LEN="${#PROMPT}"

log() {
    echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] $*" >> "$LOG_FILE"
}

log "START model=$MODEL sandbox=$SANDBOX timeout=${TIMEOUT}s prompt_len=$PROMPT_LEN prompt_hash=$PROMPT_HASH"

# ── Execute ────────────────────────────────────────────────────────
START_EPOCH="$(date +%s)"

# codex exec reads prompt from stdin via the trailing "-"
if OUTPUT="$(echo "$PROMPT" | timeout "$TIMEOUT" "$CODEX_BIN" exec --skip-git-repo-check --sandbox "$SANDBOX" --model "$MODEL" - 2>&1)"; then
    EXIT_CODE=0
else
    EXIT_CODE=$?
fi

END_EPOCH="$(date +%s)"
DURATION=$((END_EPOCH - START_EPOCH))

# Strip codex's banner/metadata for cleaner output. Codex exec emits:
#   OpenAI Codex v...
#   --------
#   workdir: ...
#   ...
#   --------
#   user
#   <prompt>
#
#   codex
#   <response>
#   tokens used
#   ...
#
# We want just the response between "codex" line and "tokens used"
RESPONSE="$(echo "$OUTPUT" | awk '
    /^codex$/ { capture=1; next }
    /^tokens used/ { capture=0 }
    capture { print }
')"

if [[ -z "$RESPONSE" ]]; then
    # Fallback: print raw output if banner-stripping failed
    RESPONSE="$OUTPUT"
fi

log "END exit=$EXIT_CODE duration=${DURATION}s response_len=${#RESPONSE}"

if [[ $EXIT_CODE -ne 0 ]]; then
    echo "ERROR: codex exec failed (exit=$EXIT_CODE, duration=${DURATION}s)" >&2
    echo "$OUTPUT" >&2
    exit $EXIT_CODE
fi

echo "$RESPONSE"
