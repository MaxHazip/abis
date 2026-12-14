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

ALL_BACKUPS=()
BACKUPS=()

FIND_RESULTS="$(mktemp)"

trap 'rm -f -- "$FIND_RESULTS"' EXIT

if ! find backups/sets \
    -mindepth 1 \
    -maxdepth 1 \
    -type d \
    -name 'set_*' \
    -print0 > "$FIND_RESULTS"; then

    echo "Failed to find backup sets" >&2
    exit 1

fi

while IFS= read -r -d '' BACKUP_PATH; do

    NAME="$(basename "$BACKUP_PATH")"

    if [[ ! "$NAME" =~ ^set_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2}_[a-zA-Z0-9]{6}$ ]]; then
        continue
    fi

    if [[ ! -d "$BACKUP_PATH" || -L "$BACKUP_PATH" ]]; then
        continue
    fi

    ALL_BACKUPS+=("$BACKUP_PATH")



done < "$FIND_RESULTS"

if (( ${#ALL_BACKUPS[@]} > 0 )); then

    SORTED_BACKUPS="$(
        printf '%s\n' "${ALL_BACKUPS[@]}" | LC_ALL=C sort -r
    )"

    mapfile -t ALL_BACKUPS <<< "$SORTED_BACKUPS"

fi

shopt -s nullglob

validate_set_structure() {

    local set_dir="$1"

    local -a dump_files=("$set_dir"/*.dump)
    local -a media_files=("$set_dir"/*.tar.gz)

    if (( ${#dump_files[@]} != 1 || ${#media_files[@]} != 1 )); then
        echo "Invalid backup set structure: $set_dir" >&2
        return 1
    fi

    local file

    for file in \
        "${dump_files[0]}" \
        "${media_files[0]}" \
        "$set_dir/SHA256SUMS"; do

        if [[ ! -f "$file" || ! -s "$file" || -L "$file" ]]; then
            echo "Invalid backup file: $file" >&2
            return 1
        fi

    done

    return 0

}

NEWEST_VALID=true

for set_dir in "${ALL_BACKUPS[@]}"; do

    if ! validate_set_structure "$set_dir"; then

        echo "Warning: skipping incomplete set: $set_dir" >&2

        if [[ "$set_dir" == "${ALL_BACKUPS[0]}" ]]; then
            NEWEST_VALID=false
        fi

        continue

    fi

    BACKUPS+=("$set_dir")

done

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

if [[ "$DRY_RUN" == false && "$NEWEST_VALID" == false ]]; then

    echo "Newest backup set is incomplete. Rotation aborted" >&2
    exit 1

fi

if [[ "$DRY_RUN" == false ]] && (( ${#BACKUPS_TO_DELETE[@]} > 0 )); then

    NEWEST_SET="${ALL_BACKUPS[0]}"

    DUMP_FILES=("$NEWEST_SET"/*.dump)
    MEDIA_BACKUPS=("$NEWEST_SET"/*.tar.gz)

    (
        cd "$NEWEST_SET"

        if ! sha256sum -- \
            "$(basename "${DUMP_FILES[0]}")" \
            "$(basename "${MEDIA_BACKUPS[0]}")" \
            | cmp -s -- SHA256SUMS -; then

            echo "Backup integrity check failed: $NEWEST_SET" >&2
            exit 1

        fi
    )

fi

DELETED_COUNT=0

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