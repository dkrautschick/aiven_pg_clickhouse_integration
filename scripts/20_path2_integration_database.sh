#!/usr/bin/env bash
# Path 2, the Aiven way: one integration (type clickhouse_postgresql) and Aiven for ClickHouse has a database
# service_<pg service>_<database>_<schema> with every table of that PostgreSQL schema. No DDL, no credentials, no connector.
# The same integration is one click in the Aiven Console (Integrations page of the service) or one Terraform resource.
# Double-checks: the integration exists, the database appears, same row count as PostgreSQL, a new row is visible at once.
# shellcheck disable=SC2016  # wait_for takes single-quoted expressions on purpose: they are evaluated on every poll
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
aiven_connect

log "Path 2 on Aiven: the integration (one command, or one click in the console)"
ensure_integration clickhouse_postgresql "$AVN_PG_NAME" \
  "{\"databases\":[{\"database\":\"$PG_DB\",\"schema\":\"$PG_SCHEMA\"}]}"
wait_for 180 "database $INTEGRATION_DB exists in ClickHouse" 'ch_db_exists "$INTEGRATION_DB"'
avn service integration-list "$AVN_CH_NAME"

log "Path 2 on Aiven: every table of the schema, queryable like any table"
chfile "$REPO/sql/20_ch_p2_integration_db.sql"
check "rows through the integration database" "$(rows_pg)" "$(chv "SELECT count() FROM \`$INTEGRATION_DB\`.beer_sales")"

log "Live, not copied: insert a row in PostgreSQL, read it from ClickHouse a moment later"
before="$(chv "SELECT count() FROM \`$INTEGRATION_DB\`.beer_sales")"
pgc -c "INSERT INTO beer_sales (country, beer_name, channel, customer_id, liters, price_eur) VALUES ('BE', 'Chimay Bleue', 'shop', 8, 12, 4.2)"
check "rows visible in ClickHouse right away" "$((before + 1))" "$(chv "SELECT count() FROM \`$INTEGRATION_DB\`.beer_sales")"
warn "Great for exploration and small lookups, rough at scale: every row of every query still travels over the wire."
warn "Dashes in the name need backticks. For speed, keep a local copy: scripts/30_path3_refreshable_mv.sh"
warn "Want your own table definition instead of the whole schema? scripts/21_path2_managed_credentials.sh"
