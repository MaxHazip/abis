#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT" || exit 1

umask 077

mkdir -p backups

exec 10> backups/.scheduled-backup.lock

if ! flock -n 10; then
    echo "Scheduled backup is already running" >&2
    exit 1
fi

OFFSITE_DIR="${OFFSITE_DIR:-}"

if [[ -z "$OFFSITE_DIR" ]]; then
    echo "OFFSITE_DIR is not configured" >&2
    exit 1
fi

mkdir -p -- "$OFFSITE_DIR"

BACKUP_SET="$(./scripts/backup-all.sh "$@")"

COPIED_SET="$OFFSITE_DIR/$(basename "$BACKUP_SET")"

if [[ -e "$COPIED_SET" || -L "$COPIED_SET" ]]; then
    echo "External backup set already exists" >&2
    exit 1
fi

if ! rsync -av -- "$BACKUP_SET" "$OFFSITE_DIR/"; then
    echo "Backup transfer failed" >&2
    exit 1
fi

(
    cd "$COPIED_SET"

    shopt -s nullglob

    DUMP_FILES=(*.dump)
    MEDIA_BACKUPS=(*.tar.gz)

    if (( ${#DUMP_FILES[@]} != 1 || ${#MEDIA_BACKUPS[@]} != 1 )); then
        echo "Invalid backup set structure: $COPIED_SET" >&2
        exit 1
    fi

    if ! sha256sum -- \
        "$(basename "${DUMP_FILES[0]}")" \
        "$(basename "${MEDIA_BACKUPS[0]}")" \
        | cmp -s -- SHA256SUMS -; then

        echo "Backup integrity check failed: $COPIED_SET" >&2
        exit 1
    fi
)

./scripts/rotate-backups.sh --apply