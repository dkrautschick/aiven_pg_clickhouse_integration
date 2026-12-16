-- PostgreSQL: change something, then look in ClickHouse how, and how fast, each path sees it.
INSERT INTO beer_sales (country, beer_name, channel, customer_id, liters, price_eur)
VALUES ('BE', 'Listing test beer', 'bar', 1, 10, 5)
RETURNING id;                                             -- note the id for the queries below

UPDATE beer_sales SET liters = 99, updated_at = now() WHERE beer_name = 'Listing test beer';

DELETE FROM beer_sales WHERE beer_name = 'Listing test beer';

-- After each statement, in ClickHouse (replace <ID> with the id from the INSERT):
--   path 1, CSV          SELECT count(), max(liters) FROM beer.p1_csv WHERE id = <ID>;                              -- never changes
--   path 2, live         SELECT count(), max(liters) FROM `service_beer-pg_defaultdb_public`.beer_sales WHERE id = <ID>;   -- at once
--   path 3, own copy     SELECT count(), max(liters) FROM beer.p3_copy WHERE id = <ID>;                             -- at the next refresh
--   path 4, Kafka CDC    SELECT count(), max(liters) FROM beer.p4_current WHERE id = <ID>;                          -- a second or two
--   path 5, native CDC   SELECT count(), max(liters) FROM beer_cdc.public_beer__sales__current WHERE id = <ID>;     -- about 10 seconds
