-- Path 4: did it arrive? Do NOT select from `service_beer-kafka`.beer_cdc_queue to look: reading a Kafka table consumes the messages.
SELECT count() FROM beer.p4_current;        -- after the snapshot: the same as SELECT count(*) FROM beer_sales in PostgreSQL

-- Change a row in PostgreSQL (05_pg_change_rows.sql), then look at every version of it (replace <ID>):
SELECT id, liters, _version, _is_deleted FROM beer.p4_cdc WHERE id = <ID> ORDER BY _version;

-- The current view hides old versions and deleted rows:
SELECT id, liters FROM beer.p4_current WHERE id = <ID>;
