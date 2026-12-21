#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
for test in verify analytics collection_check rules; do
 docker compose exec -T db psql -X -U recommender -d recommender -v ON_ERROR_STOP=1 -f "/database/experiments/$test.sql"
done
python3 tests/api_test.py
python3 tests/concurrency_test.py
