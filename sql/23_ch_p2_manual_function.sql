-- Path 2 by hand (a): the postgresql() table function with everything spelled out. Host:port, database, table,
-- user and password are in the statement; the user is a read-only role of your own (created by scripts/02_seed.sh).
-- Aiven for PostgreSQL only accepts TLS connections; ClickHouse negotiates TLS on its own.
SELECT country, round(sum(liters)) AS liters, count() AS sales
FROM postgresql('${PG_ADDR}', '${PG_DB}', 'beer_sales', '${PG_RO_USER}', '${PG_RO_PASSWORD}', '${PG_SCHEMA}')
GROUP BY country ORDER BY liters DESC LIMIT 5;
