#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT" || exit 1

COMPOSE=(docker compose "$@")

umask 077

FILENAME=abis_$(date -u "%Y-%m-%d_%H-%M-%S").dump

"${COMPOSE[@]}" exec -T db sh -c \
        'exec pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' \
        > backups/db/$FILENAME

ls -lh backups/db/

file backups/db/manual.dump

if ! docker compose -f docker-compose.prod.yml \
    exec -T db pg_restore --list \
    < backups/db/manual.dump; then

        trap rm -v "backups/db/$FILENAME" EXIT

fi