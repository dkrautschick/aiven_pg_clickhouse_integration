-- Materialized views in ClickHouse, the incremental kind: a trigger on INSERT that keeps a roll-up up to date.
-- Self-contained (its own small raw table); needs the database beer from 02_ch_schema.sql.
-- Not run against Aiven for this repository: the pattern follows the ClickHouse documentation.
DROP VIEW  IF EXISTS beer.liters_per_day_mv SYNC;
DROP TABLE IF EXISTS beer.liters_per_day SYNC;
DROP TABLE IF EXISTS beer.mv_sales SYNC;

-- the raw table: every sale
CREATE TABLE beer.mv_sales (beer_name String, country String, liters Float32, sold_at DateTime)
ENGINE = MergeTree ORDER BY (country, sold_at);

-- the target: one row per country and day, summed when parts merge
CREATE TABLE beer.liters_per_day (day Date, country String, liters Float64)
ENGINE = SummingMergeTree ORDER BY (country, day);

-- the trigger: runs on every block inserted into mv_sales, stores nothing itself
CREATE MATERIALIZED VIEW beer.liters_per_day_mv TO beer.liters_per_day AS
SELECT toDate(sold_at) AS day, country, sum(liters) AS liters
FROM beer.mv_sales
GROUP BY day, country;

INSERT INTO beer.mv_sales VALUES ('Chimay', 'BE', 12.5, now()), ('Duvel', 'BE', 15, now()), ('Weizen', 'DE', 9, now());
INSERT INTO beer.mv_sales VALUES ('Orval', 'BE', 20, now());

-- One row per insert and key until a merge: BE can show up twice here.
SELECT * FROM beer.liters_per_day ORDER BY country, liters;

-- So sum again when you query. Always right, merged or not: BE 47.5, DE 9.
SELECT country, day, sum(liters) AS liters FROM beer.liters_per_day GROUP BY country, day ORDER BY country;

-- Force the merge and look again: one row per country and day.
OPTIMIZE TABLE beer.liters_per_day FINAL;
SELECT * FROM beer.liters_per_day ORDER BY country;
