-- ClickHouse: first steps, as on the slides "First steps" and "My favourite test data". Needs 02_ch_schema.sql (database beer).
SHOW DATABASES;

CREATE TABLE IF NOT EXISTS beer.first_beers
(
    beer_name String,
    country   String,
    liters    Float32,
    sold_at   DateTime
)
ENGINE = MergeTree   -- on Aiven: becomes ReplicatedMergeTree
ORDER BY (country, sold_at);

INSERT INTO beer.first_beers VALUES
 ('Chimay', 'BE', 12.5, now()),
 ('Leffe bruin', 'BE', 9.0, now()),
 ('St. Bernardus Abt 12', 'BE', 15.0, now());

SELECT country, sum(liters) AS liters FROM beer.first_beers GROUP BY country;

-- What Aiven made of "ENGINE = MergeTree":
SELECT engine FROM system.tables WHERE database = 'beer' AND name = 'first_beers';
