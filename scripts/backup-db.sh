#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT" || exit 1

COMPOSE=(docker compose "$@")

umask 077

mkdir -p backups/db

FILENAME=abis_$(date -u "%Y-%m-%d_%H-%M-%S").mktemp

BACKUP_PATH="backups/db/$FILENAME"

trap 'rm -f -- "$BACKUP_PATH"' EXIT

"${COMPOSE[@]}" exec -T db sh -c \
        'exec pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' \
        > "BACKUP_PATH"

ls -lh backups/db/

file backups/db/manual.dump

if "${COMPOSE[@]}" exec -T db pg_restore --list < "$BACKUP_PATH"; then

        trap - EXIT

fi