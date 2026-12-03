#!/usr/bin/env bash
# Step 0: two managed services, no install, no config files. Aiven for PostgreSQL (the source of truth) and
# Aiven for ClickHouse (the sidekick), same project, same cloud. Re-runnable: existing services are kept.
# The same as code: terraform/ (then skip this script). Costs money while the services run: TERMINATE=yes scripts/99_cleanup.sh
# Double-checks: both services reach RUNNING.
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"

log "Aiven: PostgreSQL ($AVN_PG_PLAN) and ClickHouse ($AVN_CH_PLAN) in $AVN_CLOUD, project $AVN_PROJECT"
demo_cmd avn service create "$AVN_PG_NAME" -t pg         --plan "$AVN_PG_PLAN" --cloud "$AVN_CLOUD" --no-fail-if-exists
demo_cmd avn service create "$AVN_CH_NAME" -t clickhouse --plan "$AVN_CH_PLAN" --cloud "$AVN_CLOUD" --no-fail-if-exists

log "Waiting until both are RUNNING (5 to 10 minutes the first time)"
avn service wait "$AVN_PG_NAME" "$AVN_CH_NAME"
check "PostgreSQL service state" RUNNING "$(svc_state "$AVN_PG_NAME")"
check "ClickHouse service state" RUNNING "$(svc_state "$AVN_CH_NAME")"

aiven_connect
ok "PostgreSQL $(pgv 'SHOW server_version') at $PG_ADDR"
ok "ClickHouse $(chv 'SELECT version()') at $CH_HOST:$CH_PORT (native protocol, TLS)"
warn "Both services cost money while they run. When you are done: TERMINATE=yes scripts/99_cleanup.sh"
