#!/usr/bin/env bash
# ask-gemini.sh — Reliable Gemini CLI wrapper for Claude Code sessions
# Uses OAuth-authenticated Gemini CLI in headless mode
# Debate-tested architecture: stateless, fresh process per call, full env inheritance
#
# Usage:
#   ask-gemini.sh "Your prompt here"
#   ask-gemini.sh -m gemini-2.5-flash "Quick question"
#   ask-gemini.sh -o json "Give me stats too"
#   ask-gemini.sh -f prompt.txt              # Read prompt from file
#   ask-gemini.sh -t 120 "Long research task"
#   echo "piped prompt" | ask-gemini.sh
#
# Environment:
#   GEMINI_TIMEOUT    — Override default timeout (seconds, default: 120)
#   GEMINI_MODEL      — Override default model
#   GEMINI_LOG        — Override log file path

set -euo pipefail

# ── Configuration ──────────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${GEMINI_LOG:-$HOME/agent/logs/gemini-calls.log}"
LOG_DIR="$(dirname "$LOG_FILE")"
DEFAULT_TIMEOUT="${GEMINI_TIMEOUT:-120}"
DEFAULT_OUTPUT="text"
GEMINI_BIN="gemini"

# ── Argument Parsing ──────────────────────────────────────────────
MODEL=""
OUTPUT_FORMAT="$DEFAULT_OUTPUT"
TIMEOUT="$DEFAULT_TIMEOUT"
PROMPT_FILE=""
PROMPT=""
SANDBOX="false"

usage() {
    echo "Usage: ask-gemini.sh [OPTIONS] [PROMPT]"
    echo ""
    echo "Options:"
    echo "  -m MODEL     Model override (e.g., gemini-2.5-pro, gemini-2.5-flash)"
    echo "  -o FORMAT    Output format: text (default) or json"
    echo "  -t SECONDS   Timeout in seconds (default: $DEFAULT_TIMEOUT)"
    echo "  -f FILE      Read prompt from file instead of argument"
    echo "  -s           Enable sandbox mode"
    echo "  -h           Show this help"
    echo ""
    echo "Prompt can also be piped via stdin."
    exit 0
}

while getopts "m:o:t:f:sh" opt; do
    case $opt in
        m) MODEL="$OPTARG" ;;
        o) OUTPUT_FORMAT="$OPTARG" ;;
        t) TIMEOUT="$OPTARG" ;;
        f) PROMPT_FILE="$OPTARG" ;;
        s) SANDBOX="true" ;;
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
    # stdin is piped
    PROMPT="$(cat)"
else
    echo "ERROR: No prompt provided. Use -h for help." >&2
    exit 1
fi

if [[ -z "$PROMPT" ]]; then
    echo "ERROR: Empty prompt." >&2
    exit 1
fi

# ── Temp File Prompt Pattern ──────────────────────────────────────
# Write prompt to temp file then pipe via stdin to avoid the Windows
# ARG_MAX (~32KB) limit. Prior version cat'd the file back into a shell
# variable and passed via -p CLI arg, which defeated the temp file's
# purpose: gemini CLI raised "Argument list too long" on prompts >32KB
# (root cause of Phase 3.4's multi-ask gemini-provider failure).
TEMP_DIR="${TMPDIR:-/tmp}"
PROMPT_TMPFILE="$(mktemp "$TEMP_DIR/gemini-prompt-XXXXXX.txt")"
echo "$PROMPT" > "$PROMPT_TMPFILE"
trap 'rm -f "$PROMPT_TMPFILE"' EXIT

# ── Build Command ─────────────────────────────────────────────────
CMD_ARGS=()
CMD_ARGS+=("--sandbox=$SANDBOX")
CMD_ARGS+=("-o" "$OUTPUT_FORMAT")

if [[ -n "$MODEL" ]]; then
    CMD_ARGS+=("-m" "$MODEL")
fi

# Prompt is fed via stdin from the temp file (see execution below).
# No -p flag: gemini CLI auto-reads from stdin when -p is absent.

# ── Execution with Timeout ────────────────────────────────────────
START_TIME=$(date +%s)
START_ISO=$(date -Iseconds 2>/dev/null || date "+%Y-%m-%dT%H:%M:%S")
EXIT_CODE=0
RESPONSE=""

# Capture both stdout and stderr
RESPONSE_TMPFILE="$(mktemp "$TEMP_DIR/gemini-response-XXXXXX.txt")"
ERROR_TMPFILE="$(mktemp "$TEMP_DIR/gemini-error-XXXXXX.txt")"
trap 'rm -f "$PROMPT_TMPFILE" "$RESPONSE_TMPFILE" "$ERROR_TMPFILE"' EXIT

if timeout "$TIMEOUT" "$GEMINI_BIN" "${CMD_ARGS[@]}" < "$PROMPT_TMPFILE" > "$RESPONSE_TMPFILE" 2> "$ERROR_TMPFILE"; then
    EXIT_CODE=0
else
    EXIT_CODE=$?
fi

END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))
RESPONSE="$(cat "$RESPONSE_TMPFILE")"
ERRORS="$(cat "$ERROR_TMPFILE")"

# ── Error Detection & Self-Healing Messages ───────────────────────
if [[ $EXIT_CODE -ne 0 ]]; then
    # Check for specific error patterns
    if echo "$ERRORS" | grep -qi "401\|unauthorized\|auth.*expired\|oauth.*invalid\|token.*expired"; then
        echo "ERROR: OAuth token expired or invalid." >&2
        echo "RECOVERY: Run 'gemini' interactively to re-authenticate via browser." >&2
        echo "          OAuth creds are stored at ~/.gemini/oauth_creds.json" >&2
    elif echo "$ERRORS" | grep -qi "timeout\|timed.out"; then
        echo "ERROR: Gemini CLI timed out after ${TIMEOUT}s." >&2
        echo "RECOVERY: Try a shorter prompt, or increase timeout with -t flag." >&2
    elif echo "$ERRORS" | grep -qi "rate.limit\|quota\|429"; then
        echo "ERROR: Rate limited or quota exceeded." >&2
        echo "RECOVERY: Wait a few minutes and retry." >&2
    elif [[ $EXIT_CODE -eq 124 ]]; then
        # timeout command returns 124 when it kills the process
        echo "ERROR: Gemini CLI killed after ${TIMEOUT}s timeout." >&2
        echo "RECOVERY: The prompt may be too complex. Try breaking it up." >&2
    else
        echo "ERROR: Gemini CLI exited with code $EXIT_CODE" >&2
        if [[ -n "$ERRORS" ]]; then
            echo "STDERR: $ERRORS" >&2
        fi
    fi
fi

# ── Logging ───────────────────────────────────────────────────────
# Ensure log directory exists
mkdir -p "$LOG_DIR" 2>/dev/null || true

# Extract token info if JSON output
TOKENS=""
if [[ "$OUTPUT_FORMAT" == "json" && -n "$RESPONSE" ]]; then
    # Extract total token count from the nested stats JSON
    # The structure is stats.models.<model_name>.tokens.total
    TOKENS=$(echo "$RESPONSE" | grep -o '"tokens":{[^}]*"total":[0-9]*' | grep -o '"total":[0-9]*' | head -1 | grep -o '[0-9]*' || echo "")
fi

# Truncate prompt for log (first 100 chars)
PROMPT_SHORT="${PROMPT:0:100}"
if [[ ${#PROMPT} -gt 100 ]]; then
    PROMPT_SHORT="${PROMPT_SHORT}..."
fi

# Append structured log entry
{
    echo "---"
    echo "time: $START_ISO"
    echo "model: ${MODEL:-default}"
    echo "output_format: $OUTPUT_FORMAT"
    echo "duration_seconds: $DURATION"
    echo "exit_code: $EXIT_CODE"
    echo "tokens: ${TOKENS:-unknown}"
    echo "prompt_length: ${#PROMPT}"
    echo "response_length: ${#RESPONSE}"
    echo "prompt_preview: \"$PROMPT_SHORT\""
    if [[ $EXIT_CODE -ne 0 && -n "$ERRORS" ]]; then
        ERROR_SHORT="${ERRORS:0:200}"
        echo "error: \"$ERROR_SHORT\""
    fi
} >> "$LOG_FILE" 2>/dev/null || true

# ── Output ────────────────────────────────────────────────────────
if [[ $EXIT_CODE -eq 0 ]]; then
    echo "$RESPONSE"
else
    # Still output the response if there is one (partial results)
    if [[ -n "$RESPONSE" ]]; then
        echo "$RESPONSE"
    fi
    exit $EXIT_CODE
fi
