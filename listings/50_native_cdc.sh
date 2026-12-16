# Path 5, native CDC: one integration, straight from the WAL. No Kafka, no connector.
# LIMITED AVAILABILITY: Aiven enables it per project after a conversation with an Aiven Solution Architect
# (ask your Aiven account team or Aiven sales, https://aiven.io/contact).
# Needs: both services in the same project, ClickHouse on a Startup plan or higher, a primary key on every table.
# Docs: https://aiven.io/docs/products/clickhouse/howto/replicate-postgresql-cdc
avn service integration-types-list | grep postgresql_clickhouse_cdc     # does my project have CDC access?

# The destination database has to exist first: the integration does not create it and reports running / OK when it is missing.
# Needs the variables from 00_connect.sh.
clickhouse client --host "$CH_HOST" --port "$CH_PORT" --user avnadmin --password "$CH_PASSWORD" --secure \
  --query "CREATE DATABASE IF NOT EXISTS beer_cdc"

avn service integration-create -t postgresql_clickhouse_cdc -s beer-pg -d beer-clickhouse \
  --user-config-json '{"pipelines":[{"source_database":"defaultdb","destination_database":"beer_cdc","tables":[{"schema":"public","table":"beer_sales"}]}]}'

# Console instead: PostgreSQL service > Integrations > Replicate to ClickHouse (CDC). The raw API call: 50_native_cdc_api.sh
# Then, in ClickHouse: 50_ch_p5_native_cdc.sql once the initial copy is done, then 51_ch_p5_versions.sql.
