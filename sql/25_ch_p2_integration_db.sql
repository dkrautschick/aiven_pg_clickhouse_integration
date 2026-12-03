-- Path 2, managed database: the integration clickhouse_postgresql created the database `${INTEGRATION_DB}`
-- (service_<pg service>_<database>_<schema>). Every table of the schema is there, no DDL, no credentials.
-- It is the PostgreSQL database engine underneath: still live, still one round trip per query.
SHOW TABLES FROM `${INTEGRATION_DB}`;

SELECT country, round(sum(liters)) AS liters, count() AS sales
FROM `${INTEGRATION_DB}`.beer_sales
GROUP BY country ORDER BY liters DESC LIMIT 5;
