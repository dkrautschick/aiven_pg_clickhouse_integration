-- Path 5: the current state and the history. Table names: <schema>_<table>, every underscore inside a name doubled.
SELECT count() FROM beer_cdc.public_beer__sales__current;   -- the view: one row per primary key, deleted rows hidden

-- Change a row in PostgreSQL (05_pg_change_rows.sql), wait about 10 seconds, then look at its versions (replace <ID>):
SELECT id, liters, _etl_version, _etl_deleted
FROM beer_cdc.public_beer__sales
WHERE id = <ID>
ORDER BY _etl_version;

-- What engine did the integration choose?
SELECT name, engine FROM system.tables WHERE database = 'beer_cdc';
