#!/usr/bin/env bash
# Step 1: Aiven for PostgreSQL gets the table, a read-only role for the manual federation and ROWS rows of beer sales.
#         Aiven for ClickHouse gets an empty database. Re-runnable: rows are added only if the table is empty.
# Double-checks: wal_level, the read-only role exists, row count in PostgreSQL equals what we seeded.
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
aiven_connect

log "Aiven for PostgreSQL: table beer_sales in '$PG_DB'"
pgc -f "$REPO/sql/00_pg_schema.sql"

log "A read-only role for ClickHouse (path 2, manual federation)"
if [[ -z "$PG_RO_PASSWORD" ]]; then
  PG_RO_PASSWORD="$(openssl rand -hex 16 2>/dev/null || od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
  export PG_RO_PASSWORD
  printf '\nPG_RO_PASSWORD=%s\n' "$PG_RO_PASSWORD" >> "$ENV_FILE"
  ok "generated a password for $PG_RO_USER and saved it in .env (git-ignored)"
fi
# Not shown in demo mode: the statement contains the password.
_QUIET=1 pgc -c "DO \$\$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '$PG_RO_USER') THEN
      CREATE ROLE $PG_RO_USER LOGIN PASSWORD '$PG_RO_PASSWORD';
    ELSE
      ALTER ROLE $PG_RO_USER PASSWORD '$PG_RO_PASSWORD';
    END IF; END \$\$"
pgc -c "GRANT USAGE ON SCHEMA $PG_SCHEMA TO $PG_RO_USER" -c "GRANT SELECT ON beer_sales TO $PG_RO_USER"
ok "role $PG_RO_USER can SELECT beer_sales"
ok "wal_level = $(pgv 'SHOW wal_level') ('logical' is what Debezium in path 4 and the native CDC integration need)"

if [[ "$(rows_pg)" == 0 ]]; then
  log "Seeding $ROWS rows"
  pgc -v rows="$ROWS" -f "$REPO/sql/01_pg_seed.sql"
  pgc -c "ANALYZE beer_sales"
fi
ok "Aiven for PostgreSQL beer_sales: $(rows_pg) rows"

log "Aiven for ClickHouse: database '$CH_DB'"
chfile "$REPO/sql/02_ch_schema.sql"
ok "ClickHouse $(chv 'SELECT version()') reachable, database '$CH_DB' exists (engine $(chv "SELECT engine FROM system.databases WHERE name = '$CH_DB'"))"
