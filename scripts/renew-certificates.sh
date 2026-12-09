#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT" || exit 1

docker compose run --rm certbot renew --webroot -w /var/www/certbot --quiet

COMPOSE=(
    docker compose
    -f docker-compose.prod.yml
    -f docker-compose.ssl.yml
    -f docker-compose.acme.yml
)

"${COMPOSE[@]}" run --rm --no-deps certbot renew \
    --webroot -w /var/www/certbot --quiet

"${COMPOSE[@]}" exec -T nginx nginx -t

"${COMPOSE[@]}" exec -T nginx nginx -s reload

echo "Successfull"