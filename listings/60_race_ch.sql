-- The race, ClickHouse side: the same seven queries on the local copy from path 3 (beer.p3_copy).
-- Run with:  clickhouse client ... --time --multiquery < listings/60_race_ch.sql   (--time prints the seconds of each query)
SELECT count(*) FROM beer.p3_copy;
SELECT sum(liters), avg(price_eur) FROM beer.p3_copy;
SELECT country, count(*) AS sales, round(sum(liters)) AS liters FROM beer.p3_copy GROUP BY country ORDER BY liters DESC LIMIT 5;
SELECT date_trunc('month', sold_at) AS month, round(sum(price_eur)) AS revenue FROM beer.p3_copy GROUP BY month ORDER BY month;
SELECT beer_name, round(sum(liters)) AS liters FROM beer.p3_copy
WHERE country = 'DE' AND sold_at >= now() - INTERVAL 30 DAY GROUP BY beer_name ORDER BY liters DESC LIMIT 5;
SELECT customer_id, count(*) AS orders, round(sum(price_eur)) AS spent FROM beer.p3_copy GROUP BY customer_id ORDER BY orders DESC, customer_id LIMIT 5;
SELECT * FROM beer.p3_copy WHERE id = 100000;   -- the point lookup: this one PostgreSQL wins
