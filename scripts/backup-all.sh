#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT" || exit 1

COMPOSE=(docker compose "$@")

umask 077

mkdir -p backups/sets

exec 9> backups/.backup.lock

if ! flock -n 9; then
    echo "Backup is already running" >&2
    exit 1
fi

NEED_RESTART=false

cleanup() {

    local exit_code=$?

    if [[ "$NEED_RESTART" == true ]]; then

        if ! "${COMPOSE[@]}" start \
            --wait \
            --wait-timeout 120 \
            web celery celery-beat >&2; then

            echo "Failed to restart services" >&2
            exit_code=1
        
        fi
    
    fi

    if [[ -n "${TEMP_DIR:-}" && -d "$TEMP_DIR" ]]; then

        if ! rm -rf -- "$TEMP_DIR"; then
            exit_code=1
        fi
   
    fi

    exit "$exit_code"

}

TEMP_DIR=""

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

TEMP_DIR="$(mktemp -d "backups/sets/.tmp_set_$(date -u +"%Y-%m-%d_%H-%M-%S")_XXXXXX")"

FINAL_DIR="backups/sets/$(basename "$TEMP_DIR" | sed 's/^\.tmp_//')"

REQUIRED_SERVICES=(db redis web nginx celery celery-beat)

for service in "${REQUIRED_SERVICES[@]}"; do
    
    if [ -z "$("${COMPOSE[@]}" ps --status running --services "$service")" ]; then
        exit 1
    fi

done

NEED_RESTART=true

"${COMPOSE[@]}" stop web celery-beat >&2
"${COMPOSE[@]}" stop celery >&2

DB_BACKUP_PATH=$(BACKUP_DIR="$TEMP_DIR" ./scripts/backup-db.sh "$@")
MEDIA_BACKUP_PATH=$(BACKUP_DIR="$TEMP_DIR" ./scripts/backup-media.sh "$@")

if [[ ! -s "$DB_BACKUP_PATH" || ! -s "$MEDIA_BACKUP_PATH" ]]; then
    echo "Backup files are missing or empty" >&2
    exit 1
fi

if [[ "$NEED_RESTART" == true ]]; then

    if ! "${COMPOSE[@]}" start \
    --wait \
    --wait-timeout 120 \
    web celery celery-beat >&2; then

        echo "Failed to restart services" >&2
        exit 1
    else

        NEED_RESTART=false

    fi

fi

(
    cd "$TEMP_DIR"

    sha256sum \
        "$(basename "$DB_BACKUP_PATH")" \
        "$(basename "$MEDIA_BACKUP_PATH")" \
        > SHA256SUMS

    sha256sum -c SHA256SUMS >&2

)

mv -nT -- "$TEMP_DIR" "$FINAL_DIR"

if [[ -e "$TEMP_DIR" ]]; then
    echo "Failed to publish backup set" >&2
    exit 1
fi

TEMP_DIR=""

echo "Backup set created: $FINAL_DIR" >&2
printf '%s\n' "$FINAL_DIR"