# Path 2, the Aiven way: one integration, and ClickHouse has the database service_beer-pg_defaultdb_public
# (service_<pg service>_<database>_<schema>) with every table of that PostgreSQL schema.
# The same thing is one click in the Aiven Console: ClickHouse service > Integrations.
avn service integration-create -t clickhouse_postgresql -s beer-pg -d beer-clickhouse \
  --user-config-json '{"databases":[{"database":"defaultdb","schema":"public"}]}'

# The integrations that exist. The plain list also shows every integration you COULD create, as "(integration not enabled)".
avn service integration-list beer-clickhouse --json \
  | jq -r '.[] | select(.enabled) | "\(.integration_type)  \(.source_service) -> \(.dest_service)  \(.service_integration_id)"'

# Then, in ClickHouse: 20_ch_p2_integration_db.sql. Dashes in the name need backticks.
