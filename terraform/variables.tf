variable "aiven_api_token" {
  description = "Aiven API token. Leave null to use the AIVEN_TOKEN environment variable."
  type        = string
  default     = null
  sensitive   = true
}

variable "project_name" {
  description = "Name of your existing Aiven project."
  type        = string
}

variable "cloud_name" {
  description = "Cloud and region, see `avn cloud list`."
  type        = string
  default     = "google-europe-west1"
}

# The service names are part of the object names Aiven creates inside ClickHouse
# (service_<pg>, service_<pg>_<database>_<schema>, service_<kafka>). Keep them in sync with .env if you also use the scripts.
variable "pg_service_name" {
  type    = string
  default = "beer-pg"
}

variable "ch_service_name" {
  type    = string
  default = "beer-clickhouse"
}

variable "kafka_service_name" {
  type    = string
  default = "beer-kafka"
}

variable "pg_plan" {
  type    = string
  default = "startup-4"
}

variable "ch_plan" {
  description = "Integrations need Startup or higher. List what your project offers: avn service plans -t clickhouse --cloud <cloud>"
  type        = string
  default     = "startup-v2-16"
}

variable "kafka_plan" {
  description = "Kafka Connect on the Kafka nodes needs a Business or Premium plan."
  type        = string
  default     = "business-4"
}

variable "pg_database" {
  description = "PostgreSQL database exposed to ClickHouse."
  type        = string
  default     = "defaultdb"
}

variable "pg_schema" {
  description = "PostgreSQL schema exposed to ClickHouse."
  type        = string
  default     = "public"
}

variable "with_kafka" {
  description = "Path 4: also create Aiven for Apache Kafka with Kafka Connect, the Debezium connector and the clickhouse_kafka integration."
  type        = bool
  default     = false
}

variable "cdc_prefix" {
  description = "Debezium topic prefix. The topic is <prefix>.<schema>.beer_sales."
  type        = string
  default     = "cdc"
}
