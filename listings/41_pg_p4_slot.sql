-- Path 4, PostgreSQL side: what Debezium set up, and how to watch the slot.
SHOW wal_level;                       -- 'logical' on Aiven for PostgreSQL, nothing to change

-- An inactive slot keeps WAL forever and fills the disk: watch it, and drop it when the connector is gone.
SELECT slot_name, plugin, active, restart_lsn,
       pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)) AS wal_retained
FROM pg_replication_slots;

-- Debezium created the publication itself (publication.autocreate.mode = filtered):
SELECT pubname, schemaname, tablename FROM pg_publication_tables;

-- Row identity for deletes: with the default (primary key) a DELETE event carries the key in "before".
SELECT relname, relreplident FROM pg_class WHERE relname = 'beer_sales';   -- d = default (primary key), f = full
