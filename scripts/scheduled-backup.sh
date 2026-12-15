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

cleanup() {
    local exit_code=$?

    if [[ -n "$TEMP_DIR" && -d "$TEMP_DIR" ]]; then
        if ! rm -rf -- "$TEMP_DIR"; then
            echo "Failed to remove temporary backup" >&2
            exit_code=1
        fi
    fi

    exit "$exit_code"
}

TEMP_DIR="$(mktemp -d "$OFFSITE_DIR/.tmp_$(basename "$BACKUP_SET")_XXXXXX")"

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if ! rsync -av -- "$BACKUP_SET/" "$TEMP_DIR/"; then
    echo "Backup transfer failed" >&2
    exit 1
fi

(
    cd "$TEMP_DIR"

    shopt -s nullglob

    DUMP_FILES=(*.dump)
    MEDIA_BACKUPS=(*.tar.gz)

    if (( ${#DUMP_FILES[@]} != 1 || ${#MEDIA_BACKUPS[@]} != 1 )); then
        echo "Invalid backup set structure: $COPIED_SET" >&2
        exit 1
    fi

    for file in \
        "${DUMP_FILES[0]}" \
        "${MEDIA_BACKUPS[0]}" \
        SHA256SUMS; do
    
        if [[ ! -f "$file" || ! -s "$file" || -L "$file" ]]; then
            echo "Invalid backup file: $file" >&2
            exit 1
        fi
    done

    if ! sha256sum -- \
        "$(basename "${DUMP_FILES[0]}")" \
        "$(basename "${MEDIA_BACKUPS[0]}")" \
        | cmp -s -- SHA256SUMS -; then

        echo "Backup integrity check failed: $COPIED_SET" >&2
        exit 1
    fi
)

mv -nT -- "$TEMP_DIR" "$COPIED_SET"

if [[ -e "$TEMP_DIR" || -L "$TEMP_DIR" ]]; then
    echo "Failed to publish external backup set" >&2
    exit 1
fi

TEMP_DIR=""

echo "External backup set published: $COPIED_SET" >&2

./scripts/rotate-backups.sh --apply