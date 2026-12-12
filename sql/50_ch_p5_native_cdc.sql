-- Path 5 on Aiven, native CDC: nothing here creates anything. The integration postgresql_clickhouse_cdc created
--   ${CDC_DB}.${CDC_TABLE}            ReplicatedReplacingMergeTree, sorted by the primary key, every version of every row,
--                                     plus the columns _etl_version (position in the stream) and _etl_deleted (1 = deleted)
--   ${CDC_DB}.${CDC_VIEW}   a view: one row per primary key, deleted rows hidden
SHOW TABLES FROM ${CDC_DB};

-- Read the view. The data is local to ClickHouse (as in path 3) and about 10 seconds behind PostgreSQL.
SELECT country, round(sum(liters)) AS liters, count() AS sales
FROM ${CDC_DB}.${CDC_VIEW}
GROUP BY country ORDER BY liters DESC LIMIT 5;
