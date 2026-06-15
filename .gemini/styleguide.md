# multi-ask Style & Review Guide

Tells Gemini Code Assist what matters when reviewing changes to this open-source repo.

## Voice & docs

- Plain technical prose. First person only where the author speaks directly.
- No marketing-speak. Reject: "revolutionize", "unleash", "transform", "seamless", "robust", "powerful", "next-gen", "best-in-class".
- README claims must match actual behavior; any command shown must work on a fresh clone.

## Shell discipline

- Bash scripts target bash 4+ and must pass `shellcheck` clean (CI enforces this).
- `*.sh` files MUST be LF. A CRLF shebang breaks at exec on Linux/macOS; `.gitattributes` enforces `eol=lf`.
- `set -euo pipefail` at the top of every script.
- No secrets in process argv (e.g. API keys). Pass them via env, stdin, or a 0600 temp header file read with `curl -H @file`.
- Provider wrappers (`ask-*.sh`) share one interface: `-m model`, `-t timeout`, `-f file`, prompt via stdin, structured logging under `~/agent/logs/`.

## Brand / privacy separation

- No operator-private terms in shipped files: machine names, unrelated-project codenames, personal email, notification-channel IDs, internal agent names, `C:\` paths.
- Author attribution ("Clay Haworth", MIT) is intentional and stays.

## Non-goals

- Reformatting unrelated code or whitespace-only churn.
- Re-architecting the bash-only fan-out into a framework (explicit non-goal; see ARCHITECTURE.md).
