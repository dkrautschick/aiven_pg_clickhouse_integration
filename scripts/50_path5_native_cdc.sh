#!/usr/bin/env bash
# Path 5, the lazy way: native CDC. One integration (type postgresql_clickhouse_cdc) and Aiven replicates the table from the
# PostgreSQL WAL into Aiven for ClickHouse: an initial copy first, then every INSERT, UPDATE and DELETE, written in batches
# about every 10 seconds. No Kafka, no Debezium, no connector config and no SQL on the ClickHouse side.
# LIMITED AVAILABILITY: Aiven enables native CDC per project after a conversation with an Aiven Solution Architect
# (ask your Aiven account team or Aiven sales, https://aiven.io/contact, to set one up).
#   NATIVE_CDC=auto (default)  run if the project offers the integration type, otherwise say so and skip
#   NATIVE_CDC=yes             always try (the API has the last word)        NATIVE_CDC=no   skip
# Docs: https://aiven.io/docs/products/clickhouse/howto/replicate-postgresql-cdc
# Double-checks: primary key on the table, integration exists, initial copy complete (rows and sum of liters),
# INSERT / UPDATE / DELETE in PostgreSQL show up in the __current view, the base table keeps the versions.
# shellcheck disable=SC2016,SC2034  # wait_for takes single-quoted expressions on purpose: they are evaluated on every poll
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
: "${NATIVE_CDC:=auto}" "${CDC_DB:=beer_cdc}"
TYPE=postgresql_clickhouse_cdc
# Aiven names the ClickHouse table <schema>_<table> and doubles every underscore inside a name:
# public.beer_sales -> public_beer__sales, and the view with the current state -> public_beer__sales__current
CDC_TABLE="${PG_SCHEMA//_/__}_beer__sales"; CDC_VIEW="${CDC_TABLE}__current"
export CDC_DB CDC_TABLE CDC_VIEW
cur="${CDC_DB}.${CDC_VIEW}"

if [[ "$NATIVE_CDC" == no ]]; then warn "NATIVE_CDC=no: skipping native CDC"; exit 0; fi
cdc_offered() {
  avn service integration-types-list --json \
    | jq -e --arg t "$TYPE" '[.. | objects | select(.integration_type? == $t)] | length > 0' >/dev/null
}
if [[ "$NATIVE_CDC" == auto ]] && ! cdc_offered; then
  warn "Project '$AVN_PROJECT' does not offer the integration type $TYPE: native CDC is in limited availability."
  warn "Aiven enables it per project after a conversation with an Aiven Solution Architect: ask your Aiven account team or"
  warn "Aiven sales (https://aiven.io/contact) to set one up, then run this script again (NATIVE_CDC=yes tries anyway). Skipping."
  exit 0
fi
aiven_connect

log "Path 5: all PostgreSQL has to bring is a primary key"
check "primary key on ${PG_SCHEMA}.beer_sales" 1 "$(pgv "SELECT count(*) FROM pg_index i JOIN pg_class c ON c.oid = i.indrelid
  JOIN pg_namespace n ON n.oid = c.relnamespace WHERE i.indisprimary AND n.nspname = '$PG_SCHEMA' AND c.relname = 'beer_sales'")"

log "Path 5: a destination database in ClickHouse, BEFORE the integration (in the console you pick one from a list)"
# The integration does not create the database. Without it the integration still reports running / OK, while ClickHouse logs
# 'Database ... does not exist' every few seconds and PostgreSQL gets neither a slot nor a publication (seen on 14 Dec 2026).
chq "CREATE DATABASE IF NOT EXISTS ${CDC_DB}"

log "Path 5: the integration (console: PostgreSQL service > Integrations > Replicate to ClickHouse (CDC))"
ensure_integration "$TYPE" "$AVN_PG_NAME" \
  "{\"pipelines\":[{\"source_database\":\"$PG_DB\",\"destination_database\":\"$CDC_DB\",\"tables\":[{\"schema\":\"$PG_SCHEMA\",\"table\":\"beer_sales\"}]}]}"

log "Path 5: the initial copy (Aiven creates the table and a view with the current state)"
wait_for 600 "table $CDC_DB.$CDC_TABLE exists in ClickHouse" 'ch_table_exists "$CDC_DB" "$CDC_TABLE"'
wait_for 300 "view $cur exists in ClickHouse" 'ch_table_exists "$CDC_DB" "$CDC_VIEW"'
wait_for 1800 "initial copy complete: the current view has every PostgreSQL row" '[[ "$(chv "SELECT count() FROM $cur")" == "$(rows_pg)" ]]'
check "sum of liters (in dl) after the initial copy" "$(sum_pg)" "$(sum_ch "$cur")"
echo "engine of the replicated table: $(chv "SELECT engine FROM system.tables WHERE database = '$CDC_DB' AND name = '$CDC_TABLE'")"
envsubst '${CDC_DB} ${CDC_TABLE} ${CDC_VIEW}' < "$REPO/sql/50_ch_p5_native_cdc.sql" | chc --multiquery

log "Path 5: INSERT, UPDATE, DELETE in PostgreSQL (changes are written in batches, so expect about 10 seconds each)"
versions="SELECT id, liters, _etl_version, _etl_deleted FROM ${CDC_DB}.${CDC_TABLE} WHERE id = %s ORDER BY _etl_version FORMAT PrettyCompact"
id="$(pgv "INSERT INTO beer_sales (country, beer_name, channel, customer_id, liters, price_eur) VALUES ('BE', 'Native CDC beer', 'bar', 1, 10, 5) RETURNING id" | head -1)"
wait_for 120 "INSERT arrived (id $id)" '[[ "$(chv "SELECT count() FROM $cur WHERE id = $id")" == 1 ]]'
pgc -c "UPDATE beer_sales SET liters = 99, updated_at = now() WHERE id = $id"
wait_for 120 "UPDATE arrived (liters = 99)" '[[ "$(chv "SELECT liters FROM $cur WHERE id = $id")" == 99 ]]'
# shellcheck disable=SC2059  # the format string is the statement above
chq "$(printf "$versions" "$id")"
pgc -c "DELETE FROM beer_sales WHERE id = $id"
wait_for 120 "DELETE arrived (row gone from the current view)" '[[ "$(chv "SELECT count() FROM $cur WHERE id = $id")" == 0 ]]'
# shellcheck disable=SC2059
chq "$(printf "$versions" "$id")"

log "Path 5: what Aiven keeps on the PostgreSQL side for this (leave it alone while the integration is active)"
pgc -c "SELECT slot_name, active, pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)) AS wal_held
        FROM pg_replication_slots WHERE slot_name LIKE 'supabase_etl_%'"
pgc -c "SELECT pubname FROM pg_publication WHERE pubname LIKE 'aiven_cdc_%'"
warn "Read the __current view, not the base table: old versions stay there until ClickHouse merges them."
warn "There is no pause: replication stops when the integration is removed. A stalled pipeline keeps WAL on PostgreSQL,"
warn "so watch 'WAL held' (console: Integrations > Replications > View > Metrics)."
warn "DROP_INTEGRATIONS=yes scripts/99_cleanup.sh removes the integration and the replicated database."
