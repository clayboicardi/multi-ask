#!/usr/bin/env bash
# multi-diff-review.sh — Multi-reviewer parallel code review of staged git diff.
# Composes multi-ask.sh with diff capture + empty-diff guard + token cap.
#
# Usage:
#   multi-diff-review.sh                    # review staged diff
#   multi-diff-review.sh --unstaged         # review unstaged diff
#   multi-diff-review.sh --commit HEAD      # review specific commit/range

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DIFF_MODE="staged"
COMMIT_REF=""
PROVIDERS="claude,codex"
TIMEOUT=180

while [[ $# -gt 0 ]]; do
    case "$1" in
        --unstaged) DIFF_MODE="unstaged"; shift ;;
        --commit)   DIFF_MODE="commit"; COMMIT_REF="$2"; shift 2 ;;
        -p)         PROVIDERS="$2"; shift 2 ;;
        -t)         TIMEOUT="$2"; shift 2 ;;
        -h|--help)
            cat <<'EOF'
Usage: multi-diff-review.sh [--unstaged | --commit REF] [-p PROVIDERS] [-t TIMEOUT]

Review code changes via multi-provider parallel review.

Options:
  --unstaged       Review unstaged changes (default: staged)
  --commit REF     Review specific commit or range (e.g. HEAD~3..HEAD)
  -p PROVIDERS     Comma-separated provider list (default: claude,codex)
  -t SECONDS       Per-provider timeout (default: 180)

Exits early with "No diff" if there's nothing to review.
EOF
            exit 0 ;;
        *) echo "ERROR: unknown arg: $1" >&2; exit 1 ;;
    esac
done

# Capture diff
case "$DIFF_MODE" in
    staged)   DIFF=$(git diff --staged) ;;
    unstaged) DIFF=$(git diff) ;;
    commit)
        # Range ref (contains ..) → pass through; otherwise diff the single commit
        # against its parent (REF^..REF) so --commit HEAD reviews HEAD's own changes.
        if [[ "$COMMIT_REF" == *".."* ]]; then
            DIFF=$(git diff "$COMMIT_REF")
        else
            DIFF=$(git diff "${COMMIT_REF}^" "$COMMIT_REF")
        fi
        ;;
esac

if [[ -z "$DIFF" ]]; then
    echo "No diff to review (mode: $DIFF_MODE). Nothing to do."
    exit 0
fi

# Lightweight cloud-transmission notice (override: -p ollama for fully local review)
if [[ "$PROVIDERS" != "ollama" ]]; then
    echo "ℹ  Diff will be sent to: ${PROVIDERS}. For ollama-only review of sensitive diffs, use: -p ollama" >&2
fi

# Build prompt
PROMPT_FILE=$(mktemp -t multi-diff-review-prompt-XXXXXX.txt)
SYNTH_FILE=$(mktemp -t multi-diff-review-synth-XXXXXX.txt)
trap 'rm -f "$PROMPT_FILE" "$SYNTH_FILE"' EXIT

{
    echo "Review the staged diff below for correctness bugs, security issues, and obvious problems."
    echo "Focus on: logic errors, missing edge cases, security vulnerabilities (injection, auth, secrets leakage), race conditions."
    echo "Skip: style preferences, opinions on naming, refactoring suggestions."
    echo "If the diff looks fine, say so explicitly."
    echo ""
    echo "DIFF:"
    echo "─────"
    echo "$DIFF"
} > "$PROMPT_FILE"

cat > "$SYNTH_FILE" <<'EOF'
Synthesize a multi-reviewer code review.

INPUT: Each provider reviewed the same diff.

LGTM CHECK: If ALL reviewers say the diff is fine (no correctness/security issues raised), output ONLY the single line "LGTM" and stop.

Otherwise:

1. AGREEMENTS: Issues both/all reviewers raised. HIGH CONFIDENCE.
2. DISAGREEMENTS ⚠: Issues one reviewer raised but others didn't. List all provider positions per issue.
3. PRIORITY: Sort issues by severity: CORRECTNESS > SECURITY > MAINTAINABILITY > STYLE. Skip style entirely.
4. FILE:LINE: Cite specific file:line refs when providers gave them. Format: `path/to/file.ext:42`.

Be terse. No preamble. Skip praise. Issues only.
EOF

# Fan to providers
bash "$SCRIPT_DIR/multi-ask.sh" \
    -p "$PROVIDERS" \
    -s \
    -P "$SYNTH_FILE" \
    -t "$TIMEOUT" \
    -f "$PROMPT_FILE"
