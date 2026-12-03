#!/usr/bin/env bash
# Path 2, manual: query federation with nothing but open source ClickHouse SQL. Aiven for ClickHouse reads
# Aiven for PostgreSQL at query time through the postgresql() table function and an ENGINE = PostgreSQL table.
# You bring host, port, user and password yourself, exactly as you would on your own servers.
# Double-checks: a row inserted into PostgreSQL is visible in ClickHouse immediately (no copy).
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
aiven_connect
[[ -n "$PG_RO_PASSWORD" ]] || die "No password for the read-only role $PG_RO_USER: run scripts/02_seed.sh first."

log "Path 2 manual (a): postgresql() table function (top 5 countries by liters, computed in ClickHouse)"
chfile "$REPO/sql/20_ch_p2_manual_function.sql"

log "Path 2 manual (b): ENGINE = PostgreSQL table"
chfile "$REPO/sql/21_ch_p2_manual_engine.sql"
chq "SHOW CREATE TABLE ${CH_DB}.p2_manual_beer_sales FORMAT TSVRaw" | sed -E "s/'${PG_RO_PASSWORD}'/'[HIDDEN]'/"

log "Live, not copied: insert a row in PostgreSQL, read it from ClickHouse a moment later"
before="$(chv "SELECT count() FROM ${CH_DB}.p2_manual_beer_sales")"
pgc -c "INSERT INTO beer_sales (country, beer_name, channel, customer_id, liters, price_eur) VALUES ('BE', 'Orval', 'bar', 7, 25, 9.9)"
check "rows visible in ClickHouse right away" "$((before + 1))" "$(chv "SELECT count() FROM ${CH_DB}.p2_manual_beer_sales")"

warn "Works, and it is the same SQL as anywhere else. The price: a password in your DDL and SQL history, a role to rotate,"
warn "an address to keep current. A CREATE DATABASE ... ENGINE = PostgreSQL is not possible here: on Aiven, SQL creates"
warn "Replicated databases only. The next two scripts let the platform carry the credentials and the database."
