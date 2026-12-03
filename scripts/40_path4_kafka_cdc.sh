#!/usr/bin/env bash
# Path 4 on Aiven: real streaming, row by row, and still no server to install.
#   Aiven for PostgreSQL --WAL, logical replication--> Debezium (Aiven Kafka Connect) --> Aiven for Apache Kafka
#   --integration clickhouse_kafka--> Kafka engine table --materialized view--> ReplacingMergeTree in Aiven for ClickHouse
# Opt-in, because it adds a third service: Kafka with Kafka Connect on the same nodes needs a Business plan (AVN_KAFKA_PLAN).
# Run 02_seed.sh first (the connector snapshots the existing rows).
# Double-checks: connector task RUNNING, replication slot active, snapshot rows arrive, INSERT / UPDATE / DELETE in PostgreSQL
# show up in ClickHouse (the current view uses FINAL).
# shellcheck disable=SC2016,SC2034  # wait_for takes single-quoted expressions on purpose: they are evaluated on every poll
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
aiven_connect
CONNECTOR=beer-cdc; SLOT=debezium_beer; PUBLICATION=dbz_beer

log "Path 4: Aiven for Apache Kafka with Kafka Connect ($AVN_KAFKA_PLAN, 5 to 10 minutes the first time)"
demo_cmd avn service create "$AVN_KAFKA_NAME" -t kafka --plan "$AVN_KAFKA_PLAN" --cloud "$AVN_CLOUD" -c kafka_connect=true --no-fail-if-exists
avn service wait "$AVN_KAFKA_NAME"
check "Kafka service state" RUNNING "$(svc_state "$AVN_KAFKA_NAME")"
[[ "$(svc_json "$AVN_KAFKA_NAME" | jq -r '.user_config.kafka_connect')" == true ]] \
  || demo_cmd avn service update "$AVN_KAFKA_NAME" -c kafka_connect=true

log "Path 4: the topic Debezium writes to ($CDC_TOPIC; Aiven does not auto-create topics by default)"
avn service topic-get "$AVN_KAFKA_NAME" "$CDC_TOPIC" >/dev/null 2>&1 \
  || demo_cmd avn service topic-create "$AVN_KAFKA_NAME" "$CDC_TOPIC" --partitions 3 --replication 2

log "Path 4: Debezium source connector (kafka/debezium-pg-connector.json; host, user and password are filled in at run time)"
wait_for 600 "Kafka Connect answers" 'avn service connector list "$AVN_KAFKA_NAME"'
if avn service connector status "$AVN_KAFKA_NAME" "$CONNECTOR" >/dev/null 2>&1; then
  ok "connector $CONNECTOR already exists"
else
  cfg="$(jq -c --arg host "$PG_HOST" --arg port "$PG_PORT" --arg user "$PG_USER" --arg pw "$PG_PASSWORD" --arg db "$PG_DB" \
            --arg prefix "$CDC_PREFIX" --arg tbl "${PG_SCHEMA}.beer_sales" --arg name "$CONNECTOR" --arg slot "$SLOT" --arg pub "$PUBLICATION" \
        '. + {"name": $name, "database.hostname": $host, "database.port": $port, "database.user": $user, "database.password": $pw,
              "database.dbname": $db, "topic.prefix": $prefix, "table.include.list": $tbl, "slot.name": $slot, "publication.name": $pub}' \
        "$REPO/kafka/debezium-pg-connector.json")"
  demo_show "Aiven CLI" "avn service connector create $AVN_KAFKA_NAME @kafka/debezium-pg-connector.json"
  avn service connector create "$AVN_KAFKA_NAME" "$cfg"
fi
wait_for 300 "connector task is RUNNING" \
  '[[ "$(avn service connector status "$AVN_KAFKA_NAME" "$CONNECTOR" | jq -r ".status.tasks[0].state")" == RUNNING ]]'
ok "replication slot: $(pgv "SELECT slot_name || ' active=' || active FROM pg_replication_slots WHERE slot_name = '$SLOT'")"

log "Path 4: the integration clickhouse_kafka creates the Kafka engine table (no ENGINE = Kafka SQL, no broker list, no certificates)"
ensure_integration clickhouse_kafka "$AVN_KAFKA_NAME" \
  "$(jq -c --arg t "$CDC_TOPIC" '.tables[0].topics[0].name = $t' "$REPO/kafka/clickhouse-kafka-table.json")"
wait_for 180 "table $KAFKA_DB.beer_cdc_queue exists in ClickHouse" 'ch_table_exists "$KAFKA_DB" beer_cdc_queue'

log "Path 4: target table (ReplacingMergeTree), consumer (materialized view), current view"
chfile "$REPO/sql/40_ch_p4_cdc_target.sql"
cur="${CH_DB}.p4_current"

log "Path 4: the snapshot arrives"
wait_for 180 "first snapshot rows are in ClickHouse" '[[ "$(chv "SELECT count() FROM $cur")" -gt 0 ]]'
wait_for 600 "snapshot complete: ClickHouse has every PostgreSQL row" '[[ "$(chv "SELECT count() FROM $cur")" == "$(rows_pg)" ]]'

log "Path 4: INSERT, UPDATE, DELETE in PostgreSQL"
id="$(pgv "INSERT INTO beer_sales (country, beer_name, channel, customer_id, liters, price_eur) VALUES ('BE', 'CDC test beer', 'bar', 1, 10, 5) RETURNING id" | head -1)"
wait_for 60 "INSERT arrived (id $id)" '[[ "$(chv "SELECT count() FROM $cur WHERE id = $id")" == 1 ]]'
pgc -c "UPDATE beer_sales SET liters = 99, updated_at = now() WHERE id = $id"
wait_for 60 "UPDATE arrived (liters = 99)" '[[ "$(chv "SELECT liters FROM $cur WHERE id = $id")" == 99 ]]'
chq "SELECT id, liters, _version, _is_deleted FROM ${CH_DB}.p4_cdc WHERE id = $id ORDER BY _version FORMAT PrettyCompact"
pgc -c "DELETE FROM beer_sales WHERE id = $id"
wait_for 60 "DELETE arrived (row gone from the current view)" '[[ "$(chv "SELECT count() FROM $cur WHERE id = $id")" == 0 ]]'
warn "An UPDATE is an INSERT with a newer version. Query with FINAL (the view does) or merges have not run yet."
warn "Keep the slot consumed: an unused slot keeps WAL on the PostgreSQL service. DROP_INTEGRATIONS=yes scripts/99_cleanup.sh removes it."
