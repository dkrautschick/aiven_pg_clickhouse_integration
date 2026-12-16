# Clean up by hand. The integrations go BEFORE the services, so none is left dangling.
# 1. ClickHouse: what the listings created
#      DROP DATABASE IF EXISTS beer SYNC;
#      DROP DATABASE IF EXISTS beer_cdc SYNC;       -- native CDC: the replicated data stays until it is dropped

# 2. The integrations: list the ones that exist, delete each by its id
avn service integration-list beer-clickhouse --json \
  | jq -r '.[] | select(.enabled) | "\(.service_integration_id)  \(.integration_type)"'
avn service integration-delete <INTEGRATION_ID>

# 3. Path 4 only: the connector, then in PostgreSQL its slot and publication (an inactive slot keeps WAL forever)
avn service connector delete beer-kafka beer-cdc
#      SELECT pg_drop_replication_slot('debezium_beer');
#      DROP PUBLICATION IF EXISTS dbz_beer;
rm -f my-debezium-pg-connector.json beer_sales.csv

# 4. The services cost money while they run
avn service terminate --force beer-kafka
avn service terminate --force beer-clickhouse
avn service terminate --force beer-pg
