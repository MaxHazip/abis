#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT" || exit 1

COMPOSE=(docker compose "$@")

"${COMPOSE[@]}" run -T --rm --no-deps certbot renew \
    --webroot -w /var/www/certbot --quiet

"${COMPOSE[@]}" exec -T nginx nginx -t

"${COMPOSE[@]}" exec -T nginx nginx -s reload

echo "Successful"