-- Materialized views in ClickHouse, aggregate states: distinct counts and averages cannot be added up later,
-- so the view stores the half-finished calculation (-State) and the query finishes it (-Merge).
-- Needs beer.mv_sales from 70_ch_mv_incremental.sql.
-- Not run against Aiven for this repository: the pattern follows the ClickHouse documentation.
DROP VIEW  IF EXISTS beer.beer_stats_mv SYNC;
DROP TABLE IF EXISTS beer.beer_stats SYNC;

CREATE TABLE beer.beer_stats
(
    day Date, country String,
    beers      AggregateFunction(uniq, String),
    avg_liters AggregateFunction(avg, Float32)     -- the argument type must match the source column (liters is Float32)
)
ENGINE = AggregatingMergeTree ORDER BY (country, day);

CREATE MATERIALIZED VIEW beer.beer_stats_mv TO beer.beer_stats AS
SELECT toDate(sold_at) AS day, country,
       uniqState(beer_name) AS beers, avgState(liters) AS avg_liters
FROM beer.mv_sales
GROUP BY day, country;

-- The view sees only what is inserted from now on.
INSERT INTO beer.mv_sales VALUES ('Chimay', 'BE', 10, now()), ('Chimay', 'BE', 20, now()), ('Koelsch', 'DE', 5, now());
INSERT INTO beer.mv_sales VALUES ('Duvel', 'BE', 30, now());

-- Finish the calculation at query time: BE has 2 beers and an average of 20, DE 1 beer and an average of 5.
SELECT country, uniqMerge(beers) AS beers, avgMerge(avg_liters) AS avg_liters
FROM beer.beer_stats
GROUP BY country ORDER BY country;
