-- Path 5 on Aiven, native CDC: nothing here creates anything. The integration postgresql_clickhouse_cdc created
--   beer_cdc.public_beer__sales            ReplicatedReplacingMergeTree, sorted by the primary key, every version of every row,
--                                     plus the columns _etl_version (position in the stream) and _etl_deleted (1 = deleted)
--   beer_cdc.public_beer__sales__current   a view: one row per primary key, deleted rows hidden
SHOW TABLES FROM beer_cdc;

-- Read the view. The data is local to ClickHouse (as in path 3) and about 10 seconds behind PostgreSQL.
SELECT country, round(sum(liters)) AS liters, count() AS sales
FROM beer_cdc.public_beer__sales__current
GROUP BY country ORDER BY liters DESC LIMIT 5;
