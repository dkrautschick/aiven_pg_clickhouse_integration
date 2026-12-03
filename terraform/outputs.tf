output "pg_service" {
  value = aiven_pg.shop.service_name
}

output "clickhouse_service" {
  value = aiven_clickhouse.sidekick.service_name
}

output "clickhouse_host" {
  value = aiven_clickhouse.sidekick.service_host
}

# Named collection that the clickhouse_credentials integration creates inside ClickHouse
output "clickhouse_named_collection" {
  value = "service_${aiven_pg.shop.service_name}"
}

# Database that the clickhouse_postgresql integration creates inside ClickHouse
output "clickhouse_pg_database" {
  value = "service_${aiven_pg.shop.service_name}_${var.pg_database}_${var.pg_schema}"
}

# Database that the clickhouse_kafka integration creates inside ClickHouse (only with with_kafka = true)
output "clickhouse_kafka_database" {
  value = var.with_kafka ? "service_${var.kafka_service_name}" : null
}

output "pg_service_uri" {
  value     = aiven_pg.shop.service_uri
  sensitive = true
}
