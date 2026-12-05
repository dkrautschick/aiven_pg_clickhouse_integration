# The Aiven-only demo as code: two managed services and the two integrations that make
# PostgreSQL data available in ClickHouse. No connector JSON, no engine DDL, no credentials in SQL.
# After `terraform apply`: PROVISION=no scripts/run_all.sh  (the scripts find the services and integrations by name).

resource "aiven_pg" "shop" {
  project      = var.project_name
  cloud_name   = var.cloud_name
  plan         = var.pg_plan
  service_name = var.pg_service_name
}

resource "aiven_clickhouse" "sidekick" {
  project      = var.project_name
  cloud_name   = var.cloud_name
  plan         = var.ch_plan
  service_name = var.ch_service_name
}

# Managed credentials: ClickHouse gets a named collection service_<pg service>.
# Use it wherever postgresql() or ENGINE = PostgreSQL would want host, port, user and password:
#   SELECT ... FROM postgresql(`service_beer-pg`, database = 'defaultdb', table = 'beer_sales', schema = 'public')
resource "aiven_service_integration" "pg_credentials" {
  project                  = var.project_name
  integration_type         = "clickhouse_credentials"
  source_service_name      = aiven_pg.shop.service_name
  destination_service_name = aiven_clickhouse.sidekick.service_name
}

# Managed database: ClickHouse gets a database service_<pg service>_<database>_<schema>
# that mirrors the PostgreSQL tables (PostgreSQL database engine underneath, live, read and write).
resource "aiven_service_integration" "pg_to_ch" {
  project                  = var.project_name
  integration_type         = "clickhouse_postgresql"
  source_service_name      = aiven_pg.shop.service_name
  destination_service_name = aiven_clickhouse.sidekick.service_name

  clickhouse_postgresql_user_config {
    databases {
      database = var.pg_database
      schema   = var.pg_schema
    }
  }
}
