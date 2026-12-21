#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if [ ! -e .env ]; then
    umask 077
    python3 -c 'import secrets; print("POSTGRES_PASSWORD="+secrets.token_hex(24)); print("APP_PASSWORD="+secrets.token_hex(24))' > .env
fi
docker compose up -d --build
