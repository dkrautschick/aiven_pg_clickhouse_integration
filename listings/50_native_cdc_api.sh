#!/usr/bin/env bash
# Native CDC as the raw API call, the form the Aiven documentation shows. scripts/50_path5_native_cdc.sh does the same
# through the Aiven CLI (avn service integration-create calls this endpoint) and adds the checks.
# LIMITED AVAILABILITY: your Aiven project needs CDC access (ask your account team).
# Docs: https://aiven.io/docs/products/clickhouse/howto/replicate-postgresql-cdc
# Needs: both services in the same project, ClickHouse on a Startup plan or higher, a primary key on every table.
# Placeholders: <AVN_PROJECT>, <API_TOKEN>; service and database names as in .env.example.
set -euo pipefail

curl --request POST \
  --url "https://api.aiven.io/v1/project/<AVN_PROJECT>/integration" \
  --header "Authorization: Bearer <API_TOKEN>" \
  --header "Content-Type: application/json" \
  --data '{
    "integration_type": "postgresql_clickhouse_cdc",
    "source_service": "beer-pg",
    "dest_service": "beer-clickhouse",
    "user_config": {
      "pipelines": [
        {
          "source_database": "defaultdb",
          "destination_database": "beer_cdc",
          "tables": [ {"schema": "public", "table": "beer_sales"} ]
        }
      ]
    }
  }'

# Console alternative: PostgreSQL service > Integrations > "Replicate to ClickHouse (CDC)".
# Wait until the table shows "Streaming", then in ClickHouse read the CURRENT view, not the base table:
#   SELECT country, round(sum(liters)) FROM beer_cdc.public_beer__sales__current GROUP BY country;
# Naming: schema_table, and every underscore inside a name is doubled (public.beer_sales -> public_beer__sales).
# Extra columns on the base table: _etl_version (position in the stream), _etl_deleted (1 = deleted).
# Changes are written in batches: when a batch fills or every 10 seconds, so expect about 10 seconds behind.
# Watch the WAL metric of the PostgreSQL service: a stalled replication keeps WAL, like any unconsumed slot.
