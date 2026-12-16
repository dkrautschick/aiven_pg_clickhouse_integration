-- Path 5, PostgreSQL side: what native CDC created. One apply slot per pipeline, temporary slots during the initial copy.
SELECT slot_name, active, pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)) AS wal_held
FROM pg_replication_slots
WHERE slot_name LIKE 'supabase_etl_%';

SELECT pubname FROM pg_publication WHERE pubname LIKE 'aiven_cdc_%';
