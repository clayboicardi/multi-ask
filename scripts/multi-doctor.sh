#!/usr/bin/env bash
# multi-doctor.sh — Environment diagnostics for the multi-ask stack.
# Replaces octo's doctor.sh role with multi-ask-specific checks.
#
# Categories:
#   1. Providers — wrapper scripts present + executable
#   2. Auth — provider authentication state
#   3. Models — model pins (env vars)
#   4. Smoke test — multi-ask.sh end-to-end with ollama
#   5. Skills — all 9 /multi:* wrapper skills deployed
#   6. Logs — log files writable + recent activity
#
# Usage:
#   multi-doctor.sh                # full run, colored
#   multi-doctor.sh --quiet        # only show fails/warns
#   multi-doctor.sh --no-smoke     # skip the smoke test (faster)
#   multi-doctor.sh --json         # JSON output (machine-readable)

set -uo pipefail

# ── Color setup ──────────────────────────────────────────────────
if [[ -t 1 ]] && [[ "${TERM:-}" != "dumb" ]]; then
    RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; CYAN=''; NC=''
fi

# ── Argument parsing ─────────────────────────────────────────────
QUIET="false"
NO_SMOKE="false"
JSON="false"
for arg in "$@"; do
    case "$arg" in
        --quiet) QUIET="true" ;;
        --no-smoke) NO_SMOKE="true" ;;
        --json) JSON="true" ;;
        -h|--help)
            sed -n '2,18p' "$0" | sed 's/^# \?//'
            exit 0 ;;
        *) echo "ERROR: unknown arg: $arg" >&2; exit 1 ;;
    esac
done

# ── Result accumulator ───────────────────────────────────────────
RESULTS_NAME=()
RESULTS_CAT=()
RESULTS_STATUS=()   # pass | warn | fail
RESULTS_MSG=()
RESULTS_DETAIL=()

add_result() {
    RESULTS_NAME+=("$1")
    RESULTS_CAT+=("$2")
    RESULTS_STATUS+=("$3")
    RESULTS_MSG+=("$4")
    RESULTS_DETAIL+=("${5:-}")
}

# ── Category 1: Providers ────────────────────────────────────────
check_providers() {
    for p in claude codex gemini ollama cerebras; do
        local script="$HOME/.claude/scripts/ask-${p}.sh"
        if [[ ! -f "$script" ]]; then
            add_result "ask-${p}.sh" "providers" "fail" "Missing: $script"
        elif [[ ! -x "$script" ]]; then
            add_result "ask-${p}.sh" "providers" "fail" "Not executable: $script"
        else
            add_result "ask-${p}.sh" "providers" "pass" "Present + executable"
        fi
    done

    # multi-ask.sh itself
    local m="$HOME/.claude/scripts/multi-ask.sh"
    if [[ ! -f "$m" ]]; then
        add_result "multi-ask.sh" "providers" "fail" "Missing: $m"
    elif [[ ! -x "$m" ]]; then
        add_result "multi-ask.sh" "providers" "fail" "Not executable: $m"
    else
        add_result "multi-ask.sh" "providers" "pass" "Present + executable"
    fi
}

# ── Category 2: Auth ─────────────────────────────────────────────
check_auth() {
    # Claude: claude --version is a proxy for OAuth wiring
    if command -v claude >/dev/null 2>&1; then
        local v
        v="$(claude --version 2>/dev/null | head -1)"
        add_result "claude-cli" "auth" "pass" "claude CLI on PATH" "$v"
    else
        add_result "claude-cli" "auth" "fail" "claude CLI not on PATH"
    fi

    # Codex: $HOME/.codex/auth.json with chatgpt mode
    if [[ -f "$HOME/.codex/auth.json" ]]; then
        if grep -q '"auth_mode"[[:space:]]*:[[:space:]]*"chatgpt"' "$HOME/.codex/auth.json" 2>/dev/null; then
            add_result "codex-auth" "auth" "pass" "$HOME/.codex/auth.json present (chatgpt OAuth)"
        else
            add_result "codex-auth" "auth" "warn" "$HOME/.codex/auth.json present but auth_mode not 'chatgpt'"
        fi
    else
        add_result "codex-auth" "auth" "warn" "$HOME/.codex/auth.json missing — codex calls will fail"
    fi

    # Gemini: gemini --version proxy
    if command -v gemini >/dev/null 2>&1; then
        add_result "gemini-cli" "auth" "pass" "gemini CLI on PATH"
    else
        add_result "gemini-cli" "auth" "warn" "gemini CLI not on PATH — gemini-using wrappers will degrade"
    fi

    # Ollama: HTTP API reachable
    local ollama_url="http://localhost:11434/api/tags"
    if curl -s -m 3 -o /dev/null -w "%{http_code}" "$ollama_url" 2>/dev/null | grep -q "200"; then
        add_result "ollama-daemon" "auth" "pass" "Ollama HTTP API reachable at localhost:11434"
    else
        add_result "ollama-daemon" "auth" "warn" "Ollama HTTP API not reachable — local-only wrappers will fail"
    fi

    # Cerebras: CEREBRAS_API_KEY presence (opt-in provider — warn, not fail)
    if [[ -n "${CEREBRAS_API_KEY:-}" ]]; then
        add_result "cerebras-key" "auth" "pass" "CEREBRAS_API_KEY set (opt-in cerebras provider available)"
    else
        add_result "cerebras-key" "auth" "warn" "CEREBRAS_API_KEY unset — the opt-in cerebras provider will fail (fine if unused)"
    fi
}

# ── Category 3: Models (env pins) ────────────────────────────────
check_models() {
    if [[ -n "${CODEX_MODEL:-}" ]]; then
        add_result "codex-model-pin" "models" "pass" "CODEX_MODEL=${CODEX_MODEL}"
    elif [[ -n "${OCTOPUS_CODEX_MODEL:-}" ]]; then
        add_result "codex-model-pin" "models" "warn" "OCTOPUS_CODEX_MODEL=${OCTOPUS_CODEX_MODEL} (legacy name — rename to CODEX_MODEL in settings.json)"
    else
        add_result "codex-model-pin" "models" "warn" "CODEX_MODEL unset — codex defaults may drift"
    fi

    if [[ -n "${CLAUDE_SYNTHESIS_MODEL:-}" ]]; then
        add_result "claude-synth-pin" "models" "pass" "CLAUDE_SYNTHESIS_MODEL=${CLAUDE_SYNTHESIS_MODEL}"
    else
        add_result "claude-synth-pin" "models" "warn" "CLAUDE_SYNTHESIS_MODEL unset — multi-ask synthesis uses script default"
    fi

    if [[ -n "${OLLAMA_MODEL:-}" ]]; then
        add_result "ollama-model-pin" "models" "pass" "OLLAMA_MODEL=${OLLAMA_MODEL}"
    else
        add_result "ollama-model-pin" "models" "warn" "OLLAMA_MODEL unset — ask-ollama.sh uses script default (qwen3:14b)"
    fi
}

# ── Category 4: Smoke test ───────────────────────────────────────
check_smoke() {
    if [[ "$NO_SMOKE" == "true" ]]; then
        add_result "smoke-test" "smoke" "warn" "Skipped (--no-smoke)"
        return
    fi

    # Single-provider smoke (ollama is fastest + local — no quota risk)
    local out
    out="$(echo "Respond with exactly: OK" | "$HOME/.claude/scripts/multi-ask.sh" -p ollama -t 30 2>&1)"
    local exit_code=$?
    if [[ $exit_code -eq 0 ]] && grep -qi "OK" <<< "$out"; then
        add_result "smoke-test" "smoke" "pass" "multi-ask.sh -p ollama returned exit=0 and 'OK' in body"
    elif [[ $exit_code -eq 3 ]]; then
        add_result "smoke-test" "smoke" "warn" "multi-ask.sh exit=3 (partial fan) — degraded but functional"
    else
        add_result "smoke-test" "smoke" "fail" "multi-ask.sh failed (exit=$exit_code)" "$(echo "$out" | tail -3)"
    fi
}

# ── Category 5: Wrapper skills ───────────────────────────────────
check_skills() {
    local expected=(multi-research multi-prior-art multi-decide multi-falsify multi-diff-review multi-freshness-check multi-brainstorm multi-debug multi-doctor)
    for skill in "${expected[@]}"; do
        local path="$HOME/.claude/skills/${skill}/SKILL.md"
        if [[ ! -f "$path" ]]; then
            add_result "$skill" "skills" "fail" "Missing: $path"
        else
            # Frontmatter sanity: --- + name + description on first 5 lines
            if head -5 "$path" | grep -q "^---$" && head -5 "$path" | grep -q "^name:" && head -5 "$path" | grep -q "^description:"; then
                add_result "$skill" "skills" "pass" "Deployed with valid frontmatter"
            else
                add_result "$skill" "skills" "warn" "Deployed but frontmatter may be malformed"
            fi
        fi
    done
}

# ── Category 6: Logs ─────────────────────────────────────────────
check_logs() {
    local log_dir="$HOME/agent/logs"
    if [[ ! -d "$log_dir" ]]; then
        add_result "log-dir" "logs" "warn" "Log directory missing: $log_dir"
        return
    fi

    for log in multi-ask claude-calls codex-calls gemini-calls ollama-calls; do
        local f="$log_dir/${log}.log"
        if [[ ! -f "$f" ]]; then
            add_result "$log" "logs" "warn" "Log file missing: $f (no calls yet?)"
        else
            local age_min
            age_min=$(( ( $(date +%s) - $(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f" 2>/dev/null || echo 0) ) / 60 ))
            if [[ $age_min -lt 1440 ]]; then  # <24h
                add_result "$log" "logs" "pass" "Recent (modified ${age_min}m ago)"
            else
                add_result "$log" "logs" "warn" "Stale (modified ${age_min}m ago)"
            fi
        fi
    done
}

# ── Run all checks ───────────────────────────────────────────────
check_providers
check_auth
check_models
check_smoke
check_skills
check_logs

# ── Output ───────────────────────────────────────────────────────
if [[ "$JSON" == "true" ]]; then
    # JSON output (escape backslashes first, then double-quotes, on every field)
    _json_escape() {
        local s="$1"
        s="${s//\\/\\\\}"
        s="${s//\"/\\\"}"
        printf '%s' "$s"
    }
    printf '{"results":['
    for ((i = 0; i < ${#RESULTS_NAME[@]}; i++)); do
        [[ $i -gt 0 ]] && printf ','
        printf '{"name":"%s","category":"%s","status":"%s","message":"%s"}' \
            "$(_json_escape "${RESULTS_NAME[$i]}")" \
            "$(_json_escape "${RESULTS_CAT[$i]}")" \
            "$(_json_escape "${RESULTS_STATUS[$i]}")" \
            "$(_json_escape "${RESULTS_MSG[$i]}")"
    done
    printf ']}\n'
    exit 0
fi

# Human-readable output
PASS_COUNT=0
WARN_COUNT=0
FAIL_COUNT=0
LAST_CAT=""

for ((i = 0; i < ${#RESULTS_NAME[@]}; i++)); do
    case "${RESULTS_STATUS[$i]}" in
        pass) PASS_COUNT=$((PASS_COUNT + 1)) ;;
        warn) WARN_COUNT=$((WARN_COUNT + 1)) ;;
        fail) FAIL_COUNT=$((FAIL_COUNT + 1)) ;;
    esac

    # Skip pass-only items in --quiet
    if [[ "$QUIET" == "true" ]] && [[ "${RESULTS_STATUS[$i]}" == "pass" ]]; then
        continue
    fi

    # Category header
    if [[ "${RESULTS_CAT[$i]}" != "$LAST_CAT" ]]; then
        echo ""
        echo -e "${CYAN}━━━ ${RESULTS_CAT[$i]} ━━━${NC}"
        LAST_CAT="${RESULTS_CAT[$i]}"
    fi

    # Status icon + message
    case "${RESULTS_STATUS[$i]}" in
        pass) echo -e "  ${GREEN}✓${NC} ${RESULTS_NAME[$i]}: ${RESULTS_MSG[$i]}" ;;
        warn) echo -e "  ${YELLOW}⚠${NC} ${RESULTS_NAME[$i]}: ${RESULTS_MSG[$i]}" ;;
        fail) echo -e "  ${RED}✗${NC} ${RESULTS_NAME[$i]}: ${RESULTS_MSG[$i]}" ;;
    esac
    [[ -n "${RESULTS_DETAIL[$i]:-}" ]] && echo -e "      ${RESULTS_DETAIL[$i]}"
done

# Summary
echo ""
echo -e "${CYAN}━━━ Summary ━━━${NC}"
echo -e "  Total: $((PASS_COUNT + WARN_COUNT + FAIL_COUNT))"
echo -e "  ${GREEN}Pass:${NC} $PASS_COUNT  ${YELLOW}Warn:${NC} $WARN_COUNT  ${RED}Fail:${NC} $FAIL_COUNT"

# Exit code: 0 if no fails (warns OK), 1 if any fail
if [[ $FAIL_COUNT -gt 0 ]]; then
    exit 1
fi
exit 0
