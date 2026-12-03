-- Aiven for ClickHouse: the database that holds everything this demo creates.
-- On Aiven, databases created in SQL use the Replicated engine: DDL and data are replicated across the nodes of the service.
CREATE DATABASE IF NOT EXISTS ${CH_DB} ENGINE = Replicated;
