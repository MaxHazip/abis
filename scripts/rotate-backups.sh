#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT" || exit 1

KEEP_BACKUPS="${KEEP_BACKUPS:-7}"

if [[ ! "$KEEP_BACKUPS" =~ ^([1-9]|[1-9][0-9]|100)$ ]]; then

    echo "Ошибка: KEEP_BACKUPS должно быть целым числом от 1 до 100 (передано: '$KEEP_BACKUPS')" >&2
    exit 1

fi

exec 9> backups/.backup.lock

if ! flock -n 9; then
    echo "Backup is already running" >&2
    exit 1
fi

BACKUPS=()

while IFS= read -r -d '' BACKUP_PATH; do

    NAME="$(basename "$BACKUP_PATH")"

    if [[ ! "$NAME" =~ ^set_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}_[a-zA-Z0-9]{6}$ ]]; then
        continue
    fi

    if [[ ! -d "$BACKUP_PATH" || -L "$BACKUP_PATH" ]]; then
        continue
    fi

    BACKUPS+=("$BACKUP_PATH")



done < <(
    find backups/sets \
        -mindepth 1 \
        -maxdepth 1 \
        -type d \
        -name 'set_*' \
        -print0
)

if (( ${#BACKUPS[@]} > 0 )); then
    mapfile -t BACKUPS < <(
        printf '%s\n' "${BACKUPS[@]}" | LC_ALL=C sort -r
    )
fi

BACKUPS_TO_DELETE=()

if (( ${#BACKUPS[@]} > $KEEP_BACKUPS )); then 

    BACKUPS_TO_DELETE=("${BACKUPS[@]:KEEP_BACKUPS}")

fi

DRY_RUN=true

for arg in "$@"; do
    case "$arg" in
        --apply)
            DRY_RUN=false
            ;;
        *)
            echo "Unknown argument: $arg" >&2
            exit 1
            ;;
    esac
done

echo "Retention: $KEEP_BACKUPS"
echo "Found backup sets: ${#BACKUPS[@]}"

DELETED_COUNT=0

if [[ "$DRY_RUN" == false ]] && (( ${#BACKUPS_TO_DELETE[@]} > 0 )); then

    NEWEST_SET="${BACKUPS[0]}"

    shopt -s nullglob

    DUMP_FILES=("$NEWEST_SET"/*.dump)

    MEDIA_BACKUPS=("$NEWEST_SET"/*.tar.gz)


    if (( ${#DUMP_FILES[@]} != 1 || ${#MEDIA_BACKUPS[@]} != 1 )); then
        echo "Invalid backup set structure" >&2
        exit 1
    fi

    DUMP_FILE="${DUMP_FILES[0]}"
    MEDIA_BACKUP="${MEDIA_BACKUPS[0]}"

    SUM_FILE="$NEWEST_SET"/SHA256SUMS

    for file in "$DUMP_FILE" "$MEDIA_BACKUP" "$SUM_FILE"; do
        if [[ ! -f "$file" || ! -s "$file" || -L "$file" ]]; then
            echo "Invalid backup file: $file" >&2
            exit 1
        fi
    done

    (
        cd "$NEWEST_SET"

        if ! sha256sum \
            "$(basename "$DUMP_FILE")" \
            "$(basename "$MEDIA_BACKUP")" \
            | cmp -s -- SHA256SUMS -; then

            echo "Backup integrity check failed" >&2
            exit 1

        fi
    )

fi

for dir in "${BACKUPS_TO_DELETE[@]}"; do

    if [[ "$DRY_RUN" == true ]]; then
        echo "[DRY RUN] Would delete: $dir"
    else

        if [[ ! -d "$dir" || -L "$dir" ]]; then
            echo "Unsafe backup path: $dir" >&2
            exit 1
        fi

        if ! rm -rf -- "$dir"; then

            echo "Delete failed" >&2
            exit 1

        fi

        if [[ -e "$dir" || -L "$dir" ]]; then
            echo "Backup set still exists: $dir" >&2
            exit 1
        fi

        DELETED_COUNT=$((DELETED_COUNT + 1))

    fi

done

if [[ "$DRY_RUN" == true ]]; then
    echo "Dry run: nothing deleted"
else
    echo "Deleted backup sets: $DELETED_COUNT"
fi