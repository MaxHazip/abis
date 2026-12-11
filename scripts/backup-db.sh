#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT" || exit 1

COMPOSE=(docker compose "$@")

umask 077

mkdir -p backups/db

TEMP_FILE="$(mktemp backups/db/.abis_XXXXXX)"

trap 'rm -f -- "$TEMP_FILE"' EXIT

RAND_PART="${TEMP_FILE##*.abis_}"

FILENAME="abis_$(date -u +"%Y-%m-%d_%H-%M-%S")_${RAND_PART}.dump"

BACKUP_PATH="backups/db/$FILENAME"

"${COMPOSE[@]}" exec -T db sh -c \
        'exec pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' \
        > "$TEMP_FILE"



if "${COMPOSE[@]}" exec -T db pg_restore --list < "$TEMP_FILE"; then

        ln -T -- "$TEMP_FILE" "$BACKUP_PATH"
        echo "$BACKUP_PATH"

else

        exit 1

fi