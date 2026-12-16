-- The race, PostgreSQL side: seven queries on beer_sales. The same seven run in ClickHouse in 60_race_ch.sql.
-- psql prints the time of each statement; run the file twice and take the second run (warm cache).
\timing on
SELECT count(*) FROM beer_sales;
SELECT sum(liters), avg(price_eur) FROM beer_sales;
SELECT country, count(*) AS sales, round(sum(liters)) AS liters FROM beer_sales GROUP BY country ORDER BY liters DESC LIMIT 5;
SELECT date_trunc('month', sold_at) AS month, round(sum(price_eur)) AS revenue FROM beer_sales GROUP BY month ORDER BY month;
SELECT beer_name, round(sum(liters)) AS liters FROM beer_sales
WHERE country = 'DE' AND sold_at >= now() - interval '30 days' GROUP BY beer_name ORDER BY liters DESC LIMIT 5;
SELECT customer_id, count(*) AS orders, round(sum(price_eur)) AS spent FROM beer_sales GROUP BY customer_id ORDER BY orders DESC, customer_id LIMIT 5;
SELECT * FROM beer_sales WHERE id = 100000;   -- the point lookup: this one PostgreSQL wins
