# Path 4 on Aiven, the platform half: Kafka with Kafka Connect, the topic, Debezium as a managed connector and the
# integration that gives ClickHouse the Kafka table. Costs a third service (business-4) while it runs.
# Run from the repository root; needs jq.
avn service create beer-kafka -t kafka --plan business-4 --cloud <AVN_CLOUD> -c kafka_connect=true
avn service wait beer-kafka                               # several minutes
avn service topic-create beer-kafka cdc.public.beer_sales --partitions 3 --replication 2

# Debezium: the config in kafka/debezium-pg-connector.json plus where your PostgreSQL is.
# The file written here contains the password: it is git-ignored (my-*.json), delete it when you are done.
PG_PARAMS="$(avn service get beer-pg --json | jq '.service_uri_params')"
jq --argjson p "$PG_PARAMS" \
   '. + {"database.hostname": $p.host, "database.port": ($p.port | tostring), "database.user": $p.user, "database.password": $p.password}' \
   kafka/debezium-pg-connector.json > my-debezium-pg-connector.json
avn service connector create beer-kafka @my-debezium-pg-connector.json
avn service connector status beer-kafka beer-cdc          # repeat until the task is RUNNING

# The Kafka table in ClickHouse: on Aiven, ENGINE = Kafka is not available in SQL. This integration creates
# `service_beer-kafka`.beer_cdc_queue (one String column, payload) and owns brokers, TLS and credentials.
avn service integration-create -t clickhouse_kafka -s beer-kafka -d beer-clickhouse \
  --user-config-json @kafka/clickhouse-kafka-table.json

# Then, in ClickHouse: 40_ch_p4_cdc_target.sql (target table, consumer view, current view), then 41_ch_p4_check.sql.
# Messages on the topic: Aiven Console > Kafka service > Topics > cdc.public.beer_sales > Messages.
#   An event: {"before":null,"after":{...row...},"source":{"lsn":...},"op":"c"}   op: c=create u=update d=delete r=snapshot read
