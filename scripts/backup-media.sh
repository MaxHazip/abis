#!/usr/bin/env bash

set -euo pipefail
set -o noclobber

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT" || exit 1

COMPOSE=(docker compose "$@")

umask 077

mkdir -p backups/media

TEMP_FILE="$(mktemp backups/media/.abis_XXXXXX)"

trap 'rm -f -- "$TEMP_FILE"' EXIT

RAND_PART="${TEMP_FILE##*.abis_}"

FILENAME="abis_$(date -u +"%Y-%m-%d_%H-%M-%S")_${RAND_PART}.tar.gz"

BACKUP_PATH="backups/media/$FILENAME"

COMPOSE=(docker compose "$@")

"${COMPOSE[@]}" exec -T nginx \
        tar -czf - -C /app/media . \
        >| "$TEMP_FILE"

if gzip -t "$TEMP_FILE" && tar -tzf "$TEMP_FILE"; then    

    ln -T -- "$TEMP_FILE" "$BACKUP_PATH"
    echo "$BACKUP_PATH"

else

    exit 1

fi