#!/usr/bin/env bash
# Remove what the scripts created. Safe by default: only the ClickHouse database of the demo. Opt in to more:
#   DROP_INTEGRATIONS=yes   delete the integrations (clickhouse_credentials, clickhouse_postgresql, clickhouse_kafka and the
#                           native CDC integration postgresql_clickhouse_cdc with its replicated database),
#                           the Debezium connector, its replication slot and publication
#   DROP_PG=yes             drop the table beer_sales and the read-only role in Aiven for PostgreSQL
#   TERMINATE=yes           terminate the Aiven services (PostgreSQL, ClickHouse and Kafka if it exists): they cost money while they run
# Do not mix with Terraform: what terraform apply created, terraform destroy removes.
# Double-checks: no replication slot left behind on the PostgreSQL side (an inactive slot keeps WAL forever),
# neither the Debezium one nor the ones of native CDC.
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
CONNECTOR=beer-cdc; SLOT=debezium_beer; PUBLICATION=dbz_beer
: "${CDC_DB:=beer_cdc}"; CDC_TYPE=postgresql_clickhouse_cdc
cdc_slots() { pgv "SELECT count(*) FROM pg_replication_slots WHERE slot_name LIKE 'supabase_etl_%'"; }

if [[ "$(svc_state "$AVN_PG_NAME")" == RUNNING && "$(svc_state "$AVN_CH_NAME")" == RUNNING ]]; then
  aiven_connect
  log "ClickHouse: dropping database ${CH_DB}"
  chq "DROP DATABASE IF EXISTS ${CH_DB} SYNC"

  if [[ "${DROP_INTEGRATIONS:-no}" == "yes" ]]; then
    log "Integrations into $AVN_CH_NAME"
    for pair in "clickhouse_credentials:$AVN_PG_NAME" "clickhouse_postgresql:$AVN_PG_NAME" "clickhouse_kafka:$AVN_KAFKA_NAME"; do
      id="$(integration_id "${pair%%:*}" "${pair#*:}")"
      if [[ -n "$id" ]]; then avn service integration-delete "$id"; ok "deleted ${pair%%:*} ($id)"; fi
    done
    log "Debezium connector, replication slot, publication"
    if avn service connector delete "$AVN_KAFKA_NAME" "$CONNECTOR" >/dev/null 2>&1; then ok "connector $CONNECTOR deleted"; fi
    sleep 5   # give the connector a moment to release the slot
    pgc -tA -c "SELECT pg_drop_replication_slot(slot_name) FROM pg_replication_slots WHERE slot_name = '$SLOT' AND NOT active" >/dev/null 2>&1 || true
    pgc -c "DROP PUBLICATION IF EXISTS $PUBLICATION"
    id="$(integration_id "$CDC_TYPE" "$AVN_PG_NAME")"
    if [[ -n "$id" ]]; then
      log "Native CDC: the integration, then the replicated database (the data stays in ClickHouse until it is dropped)"
      avn service integration-delete "$id"; ok "deleted $CDC_TYPE ($id)"
      for _ in $(seq 1 30); do [[ "$(cdc_slots)" == 0 ]] && break; sleep 2; done   # Aiven removes its slots in the background
    fi
    chq "DROP DATABASE IF EXISTS ${CDC_DB} SYNC"
  fi
  left="$(pgv "SELECT count(*) FROM pg_replication_slots WHERE slot_name = '$SLOT' AND NOT active")"
  if [[ "$left" != 0 ]]; then warn "inactive replication slot $SLOT is still there and keeps WAL: DROP_INTEGRATIONS=yes removes it"; fi
  if [[ -z "$(integration_id "$CDC_TYPE" "$AVN_PG_NAME")" && "$(cdc_slots)" != 0 ]]; then
    warn "native CDC slots (supabase_etl_...) are still there without an integration and keep WAL. Aiven cleans them up in the"
    warn "background; if they stay: https://aiven.io/docs/products/clickhouse/howto/replicate-postgresql-cdc (manual clean-up)"
  fi

  if [[ "${DROP_PG:-no}" == "yes" ]]; then
    [[ -z "$(integration_id "$CDC_TYPE" "$AVN_PG_NAME")" ]] || die "beer_sales is still replicated by native CDC: add DROP_INTEGRATIONS=yes"
    log "PostgreSQL: dropping beer_sales and role $PG_RO_USER"
    pgc -c "DROP TABLE IF EXISTS beer_sales"
    pgc -c "DO \$\$ BEGIN IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = '$PG_RO_USER') THEN
              REVOKE ALL ON SCHEMA $PG_SCHEMA FROM $PG_RO_USER; DROP ROLE $PG_RO_USER; END IF; END \$\$"
  fi
else
  warn "PostgreSQL and ClickHouse are not both RUNNING: skipping the SQL clean-up"
fi

if [[ "${TERMINATE:-no}" == "yes" ]]; then
  log "Terminating the Aiven services"
  for s in "$AVN_KAFKA_NAME" "$AVN_CH_NAME" "$AVN_PG_NAME"; do
    [[ "$(svc_state "$s")" == MISSING ]] && continue
    if avn service terminate --force "$s"; then ok "terminated $s"; fi
  done
fi
ok "done"
