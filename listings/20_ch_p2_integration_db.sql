-- Path 2 on Aiven: the integration clickhouse_postgresql created the database `service_beer-pg_defaultdb_public`
-- (service_<pg service>_<database>_<schema>). Every table of the schema is there, no DDL, no credentials.
-- It is the PostgreSQL database engine underneath: still live, still one round trip per query.
SHOW TABLES FROM `service_beer-pg_defaultdb_public`;

SELECT country, round(sum(liters)) AS liters, count() AS sales
FROM `service_beer-pg_defaultdb_public`.beer_sales
GROUP BY country ORDER BY liters DESC LIMIT 5;
