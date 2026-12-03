#!/usr/bin/env bash
# Path 3: a refreshable materialized view. ClickHouse pulls from PostgreSQL on its own schedule into a local,
# replicated MergeTree copy. The source is the integration database of path 2 (scripts/22_...), so no credentials here either.
# Double-checks: after the first refresh both sides have the same row count and the same sum(liters);
# rows added in PostgreSQL arrive with the next refresh (we trigger it, you can also just wait 30 seconds).
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
aiven_connect
ch_db_exists "$INTEGRATION_DB" \
  || die "Integration database $INTEGRATION_DB not found: run scripts/22_path2_integration_database.sh first."

log "Path 3: a local copy and the refreshable view that fills it"
chq "DROP VIEW IF EXISTS ${CH_DB}.p3_refresh SYNC; DROP TABLE IF EXISTS ${CH_DB}.p3_copy SYNC"
chfile "$REPO/sql/30_ch_p3_refreshable.sql"
chq "SYSTEM WAIT VIEW ${CH_DB}.p3_refresh"

check "rows after the first refresh" "$(rows_pg)" "$(chv "SELECT count() FROM ${CH_DB}.p3_copy")"
check "sum of liters (in dl) after the first refresh" "$(sum_pg)" "$(sum_ch "${CH_DB}.p3_copy")"
echo "engine of the copy on Aiven: $(chv "SELECT engine FROM system.tables WHERE database = '${CH_DB}' AND name = 'p3_copy'")"

log "Path 3: new rows in PostgreSQL arrive with the next refresh"
pgc -c "INSERT INTO beer_sales (country, beer_name, channel, customer_id, liters, price_eur)
        SELECT 'BE', 'Rochefort 10', 'bar', i, 20, 8.5 FROM generate_series(1, 3) AS i"
echo "PostgreSQL: $(rows_pg) rows | copy before the refresh: $(chv "SELECT count() FROM ${CH_DB}.p3_copy") rows"
chq "SYSTEM REFRESH VIEW ${CH_DB}.p3_refresh; SYSTEM WAIT VIEW ${CH_DB}.p3_refresh"
check "rows after the next refresh" "$(rows_pg)" "$(chv "SELECT count() FROM ${CH_DB}.p3_copy")"
check "sum of liters (in dl) after the next refresh" "$(sum_pg)" "$(sum_ch "${CH_DB}.p3_copy")"

log "Path 3: what the timer says"
chfile "$REPO/sql/31_ch_p3_status.sql"
warn "Freshness = refresh interval. Seconds to minutes, not real time. For real time see path 4 (Kafka CDC) and the native CDC integration."
