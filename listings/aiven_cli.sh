# The whole demo, command by command, to copy and paste (the scripts string these together with checks).
# Placeholders: <AVN_PROJECT>, <AVN_CLOUD>, <HOST>, <NATIVE_TLS_PORT>, <PASSWORD>. Service names as in .env.example.
avn user login                                              # or: export AIVEN_AUTH_TOKEN=<token>
export AIVEN_PROJECT=<AVN_PROJECT>                          # the CLI reads this, so no --project on every call

# --- two managed services --------------------------------------------------------------------
avn service plans -t clickhouse --cloud <AVN_CLOUD>         # which plans does my project offer?
avn service create beer-pg         -t pg         --plan startup-4     --cloud <AVN_CLOUD>
avn service create beer-clickhouse -t clickhouse --plan startup-v2-16 --cloud <AVN_CLOUD>
avn service wait beer-pg beer-clickhouse

# --- connect ---------------------------------------------------------------------------------
psql "$(avn service get beer-pg --format '{service_uri}')"
# ClickHouse: native protocol over TLS; host, user, password and the port of the component "clickhouse" are in the service JSON
avn service get beer-clickhouse --json | jq '.service_uri_params, [.components[] | select(.component == "clickhouse")]'
clickhouse client --host <HOST> --port <NATIVE_TLS_PORT> --user avnadmin --password '<PASSWORD>' --secure
#   No client installed? The query editor in the Aiven Console works too, or the container from the Aiven docs:
#   docker run -it --rm clickhouse/clickhouse-server clickhouse-client --host <HOST> --port <NATIVE_TLS_PORT> --user avnadmin --password '<PASSWORD>' --secure
#   Newer clients may print "Unknown settings: allow_non_default_profile, skipping": Aiven adds a server setting of its own. Harmless.

# --- path 2, the Aiven way: database service_beer-pg_defaultdb_public ---------------------------
avn service integration-create -t clickhouse_postgresql -s beer-pg -d beer-clickhouse \
  --user-config-json '{"databases":[{"database":"defaultdb","schema":"public"}]}'
avn service integration-list beer-clickhouse
#   The list also shows every integration you could create, as "(integration not enabled)". ENABLED = true are the real ones.
#   Dashes in the name need backticks:  SELECT count() FROM `service_beer-pg_defaultdb_public`.beer_sales;

# --- path 2 with managed credentials: named collection service_beer-pg --------------------------
avn service integration-create -t clickhouse_credentials -s beer-pg -d beer-clickhouse
#   SELECT count() FROM postgresql(`service_beer-pg`, database = 'defaultdb', table = 'beer_sales', schema = 'public');

# --- path 2 by hand: nothing to do on the platform, see sql/23_... and sql/24_... ---------------

# --- path 4: Kafka + Kafka Connect, topic, Debezium connector, clickhouse_kafka integration -----
avn service create beer-kafka -t kafka --plan business-4 --cloud <AVN_CLOUD> -c kafka_connect=true
avn service wait beer-kafka
avn service topic-create beer-kafka cdc.public.beer_sales --partitions 3 --replication 2
#   fill database.hostname / port / user / password in a copy of kafka/debezium-pg-connector.json first
avn service connector create beer-kafka @my-debezium-pg-connector.json
avn service connector status beer-kafka beer-cdc
avn service integration-create -t clickhouse_kafka -s beer-kafka -d beer-clickhouse \
  --user-config-json @kafka/clickhouse-kafka-table.json
#   SELECT count() FROM beer.p4_current;   -- after sql/40_ch_p4_cdc_target.sql

# --- path 5, native CDC: one integration, straight from the WAL ----------------------------------
# Limited availability: Aiven enables it per project after a conversation with an Aiven Solution Architect.
avn service integration-types-list | grep postgresql_clickhouse_cdc     # does my project have CDC access?
#   CREATE DATABASE IF NOT EXISTS beer_cdc;   -- in ClickHouse, first: the integration does not create the destination database
avn service integration-create -t postgresql_clickhouse_cdc -s beer-pg -d beer-clickhouse \
  --user-config-json '{"pipelines":[{"source_database":"defaultdb","destination_database":"beer_cdc","tables":[{"schema":"public","table":"beer_sales"}]}]}'
#   Console: PostgreSQL service > Integrations > Replicate to ClickHouse (CDC). The raw API call: listings/50_native_cdc_api.sh
#   SELECT count() FROM beer_cdc.public_beer__sales__current;   -- the current state, about 10 seconds behind

# --- the same as code ------------------------------------------------------------------------
#   cd terraform && cp terraform.tfvars.example terraform.tfvars && terraform init && terraform apply

# --- clean up (the services cost money while they run) ----------------------------------------
avn service terminate --force beer-kafka beer-clickhouse beer-pg
