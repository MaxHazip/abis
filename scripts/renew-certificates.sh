#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR = "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT = "$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel)"

cd "$PROJECT_ROOT" || exit 1

if (! docker compose run --rm certbot renew --webroot -w /var/www/certbot --quiet) then

    exit 1

fi

alias dcssl='docker compose -f docker-compose.prod.yml -f docker-compose.ssl.yml'    

dcssl exec nginx nginx -t

dcssl exec nginx nginx -s reload