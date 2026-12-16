#!/usr/bin/env bash
# Regenerates the SQL files in listings/ from the templates in sql/, so a listing is exactly the statement the scripts run.
# ${VAR} becomes the name the demo uses by default (the service names of .env.example), or a <PLACEHOLDER> where the
# value is yours alone (host, port, password). Listings without a twin in sql/ are written by hand and left alone.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
n=0
for f in "$REPO"/sql/*.sql; do
  sed -E \
    -e 's/\$\{CH_DB\}/beer/g' \
    -e 's/\$\{INTEGRATION_DB\}/service_beer-pg_defaultdb_public/g' \
    -e 's/\$\{CRED_COLLECTION\}/service_beer-pg/g' \
    -e 's/\$\{KAFKA_DB\}/service_beer-kafka/g' \
    -e 's/\$\{PG_DB\}/defaultdb/g' \
    -e 's/\$\{PG_SCHEMA\}/public/g' \
    -e 's/\$\{PG_RO_USER\}/ch_reader/g' \
    -e 's/\$\{PG_ADDR\}/<PG_HOST>:<PG_PORT>/g' \
    -e 's/\$\{PG_RO_PASSWORD\}/<PG_RO_PASSWORD>/g' \
    -e 's/\$\{CDC_DB\}/beer_cdc/g' \
    -e 's/\$\{CDC_TABLE\}/public_beer__sales/g' \
    -e 's/\$\{CDC_VIEW\}/public_beer__sales__current/g' \
    -e 's#-f sql/#-f listings/#' \
    "$f" > "$REPO/listings/$(basename "$f")"
  n=$((n + 1))
done
# shellcheck disable=SC2016  # the pattern is a literal ${, not an expansion
if grep -l '\${' "$REPO"/listings/*.sql; then echo "ERROR: a variable was not replaced in the files above" >&2; exit 1; fi
echo "listings/: $n SQL files regenerated from sql/"
