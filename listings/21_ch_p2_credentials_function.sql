-- Path 2 with managed credentials (a): the postgresql() table function. Host, port, user and password come from the
-- named collection that the integration clickhouse_credentials created and maintains. No secret in SQL,
-- no host name or password to copy around.
SELECT country, round(sum(liters)) AS liters, count() AS sales
FROM postgresql(`service_beer-pg`, database = 'defaultdb', table = 'beer_sales', schema = 'public')
GROUP BY country ORDER BY liters DESC LIMIT 5;
