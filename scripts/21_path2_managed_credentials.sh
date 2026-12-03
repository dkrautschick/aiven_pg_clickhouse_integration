#!/usr/bin/env bash
# Path 2, managed credentials: one integration (type clickhouse_credentials) stores the connection details of the
# PostgreSQL service in a ClickHouse named collection called service_<pg service>. The SQL stays the open source SQL
# of the manual way, minus host, port, user and password.
# Double-checks: the integration exists, the named collection answers, same row count as PostgreSQL.
# shellcheck disable=SC2016  # wait_for takes single-quoted expressions on purpose: they are evaluated on every poll
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
aiven_connect

log "Path 2 managed credentials: the integration (one command, or one click in the console)"
ensure_integration clickhouse_credentials "$AVN_PG_NAME"
cred_rows() { chv "SELECT count() FROM postgresql(\`$CRED_COLLECTION\`, database = '$PG_DB', table = 'beer_sales', schema = '$PG_SCHEMA')"; }
wait_for 180 "named collection $CRED_COLLECTION answers" 'cred_rows'

log "Path 2 managed credentials (a): the table function, no secret in the statement"
chfile "$REPO/sql/23_ch_p2_credentials_function.sql"

log "Path 2 managed credentials (b): the permanent table, no secret in the DDL"
chfile "$REPO/sql/24_ch_p2_credentials_engine.sql"
chq "SHOW CREATE TABLE ${CH_DB}.p2_cred_beer_sales FORMAT TSVRaw"
check "rows through the named collection" "$(rows_pg)" "$(chv "SELECT count() FROM ${CH_DB}.p2_cred_beer_sales")"
warn "Same engine, same round trip per query as the manual way. What changed: Aiven stores the credentials and keeps them current."
