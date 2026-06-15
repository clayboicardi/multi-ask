#!/usr/bin/env bash
# uninstall.sh — Remove multi-ask scripts/skills deployed by install.sh.
# For each deployed script, restores the most recent pre-install backup
# (*.bak-pre-multi-ask-*) if one exists; otherwise removes the deployed file.
# Deployed skill directories are removed.
# Usage: bash uninstall.sh [--dry-run]

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_SCRIPTS="$PROJECT_ROOT/scripts"
PROJECT_SKILLS="$PROJECT_ROOT/skills"
DEPLOY_SCRIPTS_DIR="$HOME/.claude/scripts"
DEPLOY_SKILLS_DIR="$HOME/.claude/skills"

DRY_RUN="false"
for arg in "$@"; do
    case "$arg" in
        --dry-run) DRY_RUN="true" ;;
        -h|--help)
            cat <<'EOF'
Usage: bash uninstall.sh [--dry-run]

Removes the multi-ask files install.sh deployed:
  ~/.claude/scripts/<name>.sh   restore newest .bak-pre-multi-ask-* if present, else remove
  ~/.claude/skills/<name>/       removed

Options:
  --dry-run   Print actions without making changes

Backups (*.bak-pre-multi-ask-*) are left in place; remove them manually if desired.
EOF
            exit 0
            ;;
        *) echo "ERROR: unknown arg: $arg" >&2; exit 1 ;;
    esac
done

CHANGES=0

restore_or_remove() {
    local target="$1"
    local name; name="$(basename "$target")"

    # Find newest backup, if any.
    local newest_bak="" b
    for b in "${target}".bak-pre-multi-ask-*; do
        [[ -e "$b" ]] || continue
        if [[ -z "$newest_bak" ]] || [[ "$b" -nt "$newest_bak" ]]; then
            newest_bak="$b"
        fi
    done

    if [[ ! -e "$target" ]] && [[ -z "$newest_bak" ]]; then
        return 0  # nothing deployed and no backup — nothing to do
    fi

    if [[ -n "$newest_bak" ]]; then
        echo "  ↺ $name (restore from $(basename "$newest_bak"))"
        CHANGES=$((CHANGES + 1))
        if [[ "$DRY_RUN" == "false" ]]; then
            cp "$newest_bak" "$target"
            # Restored scripts must stay executable (cp uses the umask default).
            [[ "$target" == *.sh ]] && chmod +x "$target"
        fi
    else
        echo "  - $name (remove)"
        CHANGES=$((CHANGES + 1))
        [[ "$DRY_RUN" == "false" ]] && rm -f "$target"
    fi
    # Always succeed: a trailing `[[ … ]] && cmd` that short-circuits in dry-run
    # would otherwise return non-zero and trip the caller's `set -e`.
    return 0
}

echo "=== multi-ask uninstall ==="
echo "Dry run: $DRY_RUN"
echo ""

# Scripts: restore-or-remove each one this project ships
if [[ -d "$PROJECT_SCRIPTS" ]]; then
    echo "--- scripts/ in $DEPLOY_SCRIPTS_DIR ---"
    for src in "$PROJECT_SCRIPTS"/*.sh; do
        [[ -f "$src" ]] || continue
        restore_or_remove "$DEPLOY_SCRIPTS_DIR/$(basename "$src")"
    done
    echo ""
fi

# Skills: restore-or-remove each FILE this project deployed (mirrors install.sh),
# then drop the skill dir only if it ends up empty. This honors the backup
# promise for skills too, and never deletes files multi-ask did not deploy.
if [[ -d "$PROJECT_SKILLS" ]] && compgen -G "$PROJECT_SKILLS/*/" >/dev/null; then
    echo "--- skills/ in $DEPLOY_SKILLS_DIR ---"
    for skill_dir in "$PROJECT_SKILLS"/*/; do
        skill_name="$(basename "$skill_dir")"
        echo "  [$skill_name]"
        while IFS= read -r -d '' src; do
            rel="${src#"$skill_dir"}"
            restore_or_remove "$DEPLOY_SKILLS_DIR/$skill_name/$rel"
        done < <(find "$skill_dir" -type f -print0)
        # Drop the skill dir only if empty (leaves any user files / backups behind).
        if [[ "$DRY_RUN" == "false" ]] && [[ -d "$DEPLOY_SKILLS_DIR/$skill_name" ]]; then
            rmdir "$DEPLOY_SKILLS_DIR/$skill_name" 2>/dev/null || true
        fi
    done
    echo ""
fi

echo "Changes: $CHANGES"
if [[ "$DRY_RUN" == "true" ]]; then
    echo "(dry-run — no files modified)"
else
    echo "Uninstall complete."
fi
