-- Path 2, managed credentials (a): the same table function, but host, port, user and password come from a named
-- collection that the integration clickhouse_credentials created and maintains. No secret in SQL,
-- no host name or password to copy around.
SELECT country, round(sum(liters)) AS liters, count() AS sales
FROM postgresql(`${CRED_COLLECTION}`, database = '${PG_DB}', table = 'beer_sales', schema = '${PG_SCHEMA}')
GROUP BY country ORDER BY liters DESC LIMIT 5;
