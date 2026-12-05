#!/usr/bin/env bash
# Path 1: the caveman way, between two managed services. COPY out of Aiven for PostgreSQL, INSERT into Aiven for ClickHouse,
# and watch the copy go stale. Host, port and password of both ends come from the platform at run time; TLS is always on.
# Double-checks: row counts equal right after the load, difference equals the rows added afterwards (stale on purpose).
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
aiven_connect
FILE="${TMPDIR:-/tmp}/beer_sales.csv"

log "Path 1: export from PostgreSQL ($FILE)"
pgc -c "\copy (SELECT * FROM beer_sales ORDER BY id) TO '$FILE' CSV HEADER"
ok "$(($(wc -l < "$FILE") - 1)) rows exported, $(du -h "$FILE" | cut -f1)"

log "Path 1: import into ClickHouse"
chfile "$REPO/sql/10_ch_p1_csv.sql"
chq "TRUNCATE TABLE ${CH_DB}.p1_csv"
# best_effort because PostgreSQL writes timestamps like 2026-10-31 12:00:00.123456+00
chc --date_time_input_format=best_effort --query "INSERT INTO ${CH_DB}.p1_csv FORMAT CSVWithNames" < "$FILE"
pg_rows="$(rows_pg)"
check "rows after the load (PostgreSQL = ClickHouse)" "$pg_rows" "$(chv "SELECT count() FROM ${CH_DB}.p1_csv")"

log "Path 1: the stale-the-moment-you-press-Enter part"
pgc -c "INSERT INTO beer_sales (country, beer_name, channel, customer_id, liters, price_eur)
        SELECT 'BE', 'Westvleteren 12', 'bar', i, 33, 12.5 FROM generate_series(1, 5) AS i"
echo "PostgreSQL: $(rows_pg) rows | ClickHouse: $(chv "SELECT count() FROM ${CH_DB}.p1_csv") rows"
check "rows ClickHouse has not seen" 5 "$(( $(rows_pg) - $(chv "SELECT count() FROM ${CH_DB}.p1_csv") ))"
warn "That is the whole trade-off: simple, but you re-run it by hand and it moves everything every time."
rm -f "$FILE"
