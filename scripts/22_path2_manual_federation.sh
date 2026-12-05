#!/usr/bin/env bash
# Path 2 by hand, still on Aiven: what the two integrations (scripts 20 and 21) take off your hands. Aiven for ClickHouse
# reads Aiven for PostgreSQL through the postgresql() table function and an ENGINE = PostgreSQL table, and this time
# host, port, user and password are yours to bring. The reason to do it anyway: a role of your own, here a read-only one.
# Double-checks: a row inserted into PostgreSQL is visible in ClickHouse immediately (no copy).
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
aiven_connect
[[ -n "$PG_RO_PASSWORD" ]] || die "No password for the read-only role $PG_RO_USER: run scripts/02_seed.sh first."

log "Path 2 by hand (a): postgresql() table function (top 5 countries by liters, computed in ClickHouse)"
chfile "$REPO/sql/23_ch_p2_manual_function.sql"

log "Path 2 by hand (b): ENGINE = PostgreSQL table"
chfile "$REPO/sql/24_ch_p2_manual_engine.sql"
chq "SHOW CREATE TABLE ${CH_DB}.p2_manual_beer_sales FORMAT TSVRaw" | sed -E "s/'${PG_RO_PASSWORD}'/'[HIDDEN]'/"

log "Live, not copied: insert a row in PostgreSQL, read it from ClickHouse a moment later"
before="$(chv "SELECT count() FROM ${CH_DB}.p2_manual_beer_sales")"
pgc -c "INSERT INTO beer_sales (country, beer_name, channel, customer_id, liters, price_eur) VALUES ('BE', 'Orval', 'bar', 7, 25, 9.9)"
check "rows visible in ClickHouse right away" "$((before + 1))" "$(chv "SELECT count() FROM ${CH_DB}.p2_manual_beer_sales")"

warn "Works, with a role you control. The price: a password in your DDL and SQL history, a role to rotate, an address"
warn "to keep current. That is exactly what the integrations of scripts 20 and 21 carry for you."
warn "CREATE DATABASE ... ENGINE = PostgreSQL by hand is not possible on Aiven (SQL creates Replicated databases only):"
warn "the clickhouse_postgresql integration is the way to that engine."
