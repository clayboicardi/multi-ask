#!/usr/bin/env bash
# install.sh — Deploy multi-ask scripts from project canonical sources to ~/.claude/scripts/
# Usage: bash install.sh [--dry-run] [--no-backup]
#
# Backs up any existing deployed files to ~/.claude/scripts/*.bak-pre-multi-ask-<ts>
# unless --no-backup is given.

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_SCRIPTS="$PROJECT_ROOT/scripts"
PROJECT_SKILLS="$PROJECT_ROOT/skills"
DEPLOY_SCRIPTS_DIR="$HOME/.claude/scripts"
DEPLOY_SKILLS_DIR="$HOME/.claude/skills"
TS="$(date +%Y%m%d-%H%M%S)"

DRY_RUN="false"
BACKUP="true"

for arg in "$@"; do
    case "$arg" in
        --dry-run)   DRY_RUN="true" ;;
        --no-backup) BACKUP="false" ;;
        -h|--help)
            cat <<'EOF'
Usage: bash install.sh [--dry-run] [--no-backup]

Deploys project canonical sources to runtime locations:
  scripts/*.sh         → ~/.claude/scripts/
  skills/<name>/...    → ~/.claude/skills/<name>/

Options:
  --dry-run   Print actions without making changes
  --no-backup Don't back up existing files before overwrite

Backups go to <target>.bak-pre-multi-ask-<ts> for changed files.
EOF
            exit 0
            ;;
        *) echo "ERROR: unknown arg: $arg" >&2; exit 1 ;;
    esac
done

CHANGES=0

deploy_file() {
    local src="$1" target="$2"
    local name; name="$(basename "$src")"

    if [[ -f "$target" ]]; then
        if diff -q "$src" "$target" >/dev/null 2>&1; then
            echo "  ✓ $name (up-to-date)"
            return 0
        else
            echo "  ↻ $name (will update)"
            CHANGES=$((CHANGES + 1))
            if [[ "$DRY_RUN" == "false" ]] && [[ "$BACKUP" == "true" ]]; then
                cp "$target" "${target}.bak-pre-multi-ask-${TS}"
                echo "    backup: $(basename "${target}.bak-pre-multi-ask-${TS}")"
            fi
        fi
    else
        echo "  + $name (new)"
        CHANGES=$((CHANGES + 1))
    fi

    if [[ "$DRY_RUN" == "false" ]]; then
        mkdir -p "$(dirname "$target")"
        cp "$src" "$target"
        # Set exec bit on .sh files
        if [[ "$src" == *.sh ]]; then
            chmod +x "$target"
        fi
    fi
}

echo "=== multi-ask install ==="
echo "Project: $PROJECT_ROOT"
echo "Dry run: $DRY_RUN"
echo "Backup:  $BACKUP"
echo ""

# Deploy scripts/
if [[ -d "$PROJECT_SCRIPTS" ]]; then
    mkdir -p "$DEPLOY_SCRIPTS_DIR"
    echo "--- scripts/ → $DEPLOY_SCRIPTS_DIR ---"
    for src in "$PROJECT_SCRIPTS"/*.sh; do
        [[ -f "$src" ]] || continue
        deploy_file "$src" "$DEPLOY_SCRIPTS_DIR/$(basename "$src")"
    done
    echo ""
fi

# Deploy skills/ (each subdir is a skill, copy all files preserving structure)
if [[ -d "$PROJECT_SKILLS" ]] && compgen -G "$PROJECT_SKILLS/*/" >/dev/null; then
    mkdir -p "$DEPLOY_SKILLS_DIR"
    echo "--- skills/ → $DEPLOY_SKILLS_DIR ---"
    for skill_dir in "$PROJECT_SKILLS"/*/; do
        skill_name="$(basename "$skill_dir")"
        echo "  [$skill_name]"
        while IFS= read -r -d '' src; do
            rel="${src#"$skill_dir"}"
            deploy_file "$src" "$DEPLOY_SKILLS_DIR/$skill_name/$rel"
        done < <(find "$skill_dir" -type f -print0)
    done
    echo ""
fi

echo "Changes: $CHANGES"
if [[ "$DRY_RUN" == "true" ]]; then
    echo "(dry-run — no files modified)"
else
    echo "Install complete."
    if [[ $CHANGES -gt 0 ]]; then
        echo ""
        echo "Verify with: ~/.claude/scripts/multi-ask.sh -h"
    fi
fi
