#!/usr/bin/env bash
# install.sh — Deploy multi-ask scripts from project canonical sources to ~/.claude/scripts/
# Usage: bash install.sh [--dry-run] [--no-backup]
#
# Backs up any existing deployed files to ~/.claude/scripts/*.bak-pre-multi-ask-<ts>
# unless --no-backup is given.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_SCRIPTS="$SCRIPT_DIR/scripts"
DEPLOY_DIR="$HOME/.claude/scripts"
TS="$(date +%Y%m%d-%H%M%S)"

DRY_RUN="false"
BACKUP="true"

for arg in "$@"; do
    case "$arg" in
        --dry-run)   DRY_RUN="true" ;;
        --no-backup) BACKUP="false" ;;
        -h|--help)
            echo "Usage: bash install.sh [--dry-run] [--no-backup]"
            echo "  --dry-run   Print actions without making changes"
            echo "  --no-backup Don't back up existing files before overwrite"
            exit 0
            ;;
        *) echo "ERROR: unknown arg: $arg" >&2; exit 1 ;;
    esac
done

if [[ ! -d "$PROJECT_SCRIPTS" ]]; then
    echo "ERROR: project scripts dir not found: $PROJECT_SCRIPTS" >&2
    exit 1
fi

mkdir -p "$DEPLOY_DIR"

echo "=== multi-ask install ==="
echo "Source: $PROJECT_SCRIPTS"
echo "Target: $DEPLOY_DIR"
echo "Dry run: $DRY_RUN"
echo "Backup:  $BACKUP"
echo ""

CHANGES=0
for src in "$PROJECT_SCRIPTS"/*.sh; do
    name="$(basename "$src")"
    target="$DEPLOY_DIR/$name"

    if [[ -f "$target" ]]; then
        if diff -q "$src" "$target" >/dev/null 2>&1; then
            echo "  ✓ $name (already up-to-date)"
            continue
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
        cp "$src" "$target"
        chmod +x "$target"
    fi
done

echo ""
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
