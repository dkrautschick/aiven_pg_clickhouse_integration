# ---- Path 4, optional (var.with_kafka): real streaming without running Kafka or Debezium yourself -----------------
# Aiven for PostgreSQL --WAL--> Debezium on Aiven Kafka Connect --> Aiven for Apache Kafka --clickhouse_kafka--> ClickHouse
# The table beer_sales has to exist before the connector starts: run scripts/02_seed.sh first, then apply with with_kafka = true.

locals {
  cdc_topic = "${var.cdc_prefix}.${var.pg_schema}.beer_sales"
}

resource "aiven_kafka" "events" {
  count        = var.with_kafka ? 1 : 0
  project      = var.project_name
  cloud_name   = var.cloud_name
  plan         = var.kafka_plan
  service_name = var.kafka_service_name

  kafka_user_config {
    kafka_connect = true
  }
}

# Aiven does not auto-create topics by default: one topic per captured table, <prefix>.<schema>.<table>.
resource "aiven_kafka_topic" "beer_sales_cdc" {
  count        = var.with_kafka ? 1 : 0
  project      = var.project_name
  service_name = aiven_kafka.events[0].service_name
  topic_name   = local.cdc_topic
  partitions   = 3
  replication  = 2
}

# Debezium reads the WAL of the PostgreSQL service through logical replication (pgoutput, a slot, a publication).
resource "aiven_kafka_connector" "beer_cdc" {
  count          = var.with_kafka ? 1 : 0
  project        = var.project_name
  service_name   = aiven_kafka.events[0].service_name
  connector_name = "beer-cdc"

  config = {
    "name"                           = "beer-cdc" # must be the same as connector_name
    "connector.class"                = "io.debezium.connector.postgresql.PostgresConnector"
    "plugin.name"                    = "pgoutput"
    "database.hostname"              = aiven_pg.shop.service_host
    "database.port"                  = tostring(aiven_pg.shop.service_port)
    "database.user"                  = aiven_pg.shop.service_username
    "database.password"              = aiven_pg.shop.service_password
    "database.dbname"                = var.pg_database
    "database.sslmode"               = "require"
    "topic.prefix"                   = var.cdc_prefix
    "table.include.list"             = "${var.pg_schema}.beer_sales"
    "slot.name"                      = "debezium_beer"
    "publication.name"               = "dbz_beer"
    "publication.autocreate.mode"    = "filtered"
    "snapshot.mode"                  = "initial"
    "decimal.handling.mode"          = "string"
    "tombstones.on.delete"           = "false"
    "key.converter"                  = "org.apache.kafka.connect.json.JsonConverter"
    "key.converter.schemas.enable"   = "false"
    "value.converter"                = "org.apache.kafka.connect.json.JsonConverter"
    "value.converter.schemas.enable" = "false"
  }

  depends_on = [aiven_kafka_topic.beer_sales_cdc]
}

# The topic becomes the ClickHouse table `service_<kafka service>`.beer_cdc_queue (Kafka engine underneath).
# On Aiven this is the only way to get a Kafka engine table: ENGINE = Kafka is not available in SQL.
# JSONAsString puts each Debezium event into the single String column `payload`;
# sql/40_ch_p4_cdc_target.sql adds the materialized view that picks it apart.
resource "aiven_service_integration" "kafka_to_ch" {
  count                    = var.with_kafka ? 1 : 0
  project                  = var.project_name
  integration_type         = "clickhouse_kafka"
  source_service_name      = aiven_kafka.events[0].service_name
  destination_service_name = aiven_clickhouse.sidekick.service_name

  clickhouse_kafka_user_config {
    tables {
      name              = "beer_cdc_queue"
      group_name        = "clickhouse-beer"
      data_format       = "JSONAsString"
      auto_offset_reset = "earliest"

      columns {
        name = "payload"
        type = "String"
      }

      topics {
        name = local.cdc_topic
      }
    }
  }

  depends_on = [aiven_kafka_topic.beer_sales_cdc]
}
