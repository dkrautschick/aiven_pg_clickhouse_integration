-- Path 2, manual (a): the postgresql() table function. Plain open source ClickHouse, nothing Aiven-specific:
-- host:port, database, table, user and password are in the statement. One-off, ad hoc.
-- Aiven for PostgreSQL only accepts TLS connections; ClickHouse negotiates TLS on its own.
SELECT country, round(sum(liters)) AS liters, count() AS sales
FROM postgresql('${PG_ADDR}', '${PG_DB}', 'beer_sales', '${PG_RO_USER}', '${PG_RO_PASSWORD}', '${PG_SCHEMA}')
GROUP BY country ORDER BY liters DESC LIMIT 5;
