#!/usr/bin/env bash
# Shared helpers. Source this file, do not run it.
# Everything in this repository runs against Aiven: the services are found by name through the Aiven CLI,
# hosts, ports and passwords are read from the platform at run time and never written to disk.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
ENV_FILE="${ENV_FILE:-$REPO/.env}"
# shellcheck disable=SC1090
[[ -f "$ENV_FILE" ]] && source "$ENV_FILE"

: "${AVN_PROJECT:=${AIVEN_PROJECT:-}}"
: "${AVN_CLOUD:=google-europe-west1}" "${AVN_PG_PLAN:=startup-4}" "${AVN_CH_PLAN:=startup-v2-16}"
: "${AVN_PG_NAME:=beer-pg}" "${AVN_CH_NAME:=beer-clickhouse}"
: "${AVN_PG_DATABASE:=defaultdb}" "${AVN_PG_SCHEMA:=public}"
: "${AVN_KAFKA_NAME:=beer-kafka}" "${AVN_KAFKA_PLAN:=business-4}" "${CDC_PREFIX:=cdc}"
: "${CH_DB:=beer}" "${CH_CLIENT:=clickhouse client}" "${ROWS:=200000}" "${RACE_ROUNDS:=3}"
: "${PG_RO_USER:=ch_reader}" "${PG_RO_PASSWORD:=}"

# Names that Aiven derives from the service names. Dashes are fine, but need backticks in ClickHouse SQL.
CRED_COLLECTION="service_${AVN_PG_NAME}"                                     # named collection (integration clickhouse_credentials)
INTEGRATION_DB="service_${AVN_PG_NAME}_${AVN_PG_DATABASE}_${AVN_PG_SCHEMA}"  # database (integration clickhouse_postgresql)
KAFKA_DB="service_${AVN_KAFKA_NAME}"                                         # database (integration clickhouse_kafka)
CDC_TOPIC="${CDC_PREFIX}.${AVN_PG_SCHEMA}.beer_sales"
PG_DB="$AVN_PG_DATABASE"; PG_SCHEMA="$AVN_PG_SCHEMA"
export CH_DB ROWS PG_DB PG_SCHEMA PG_RO_USER PG_RO_PASSWORD CRED_COLLECTION INTEGRATION_DB KAFKA_DB CDC_TOPIC

log()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m  OK  %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  !!  %s\033[0m\n' "$*"; }
die()  { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "'$1' not found in PATH"; }

need avn; need jq; need psql; need envsubst
[[ -n "$AVN_PROJECT" ]] || die "Set AVN_PROJECT in .env (cp .env.example .env) and log in with 'avn user login'."
export AIVEN_PROJECT="$AVN_PROJECT"   # the Aiven CLI reads this, so no --project on every call

# --- Demo mode -------------------------------------------------------------------------------
# DEMO=yes (or run_all.sh --demo): before every statement that goes to PostgreSQL or ClickHouse, print it and wait for a key,
# then run it, so the audience sees the statement first and the result second.
#   [Enter] run it   [c] no more pauses (statements are still printed)   [q] quit
# DEMO=full also shows the one-value queries behind the checks. Without a terminal nothing waits (statements are printed only).
# The password of the read-only role is replaced by [HIDDEN] in what is shown, the real one is what runs.
export DEMO="${DEMO:-no}"
[[ "$DEMO" == no ]] || export DEMO_NOPAUSE_FILE="${DEMO_NOPAUSE_FILE:-$(mktemp -u)}"
_tty_ok() { { : </dev/tty; } 2>/dev/null; }
demo_show() {   # demo_show <label> <text>
  [[ "$DEMO" == no || -n "${_QUIET:-}" ]] && return 0
  local text="$2"
  [[ -n "$PG_RO_PASSWORD" ]] && text="${text//"$PG_RO_PASSWORD"/[HIDDEN]}"
  if _tty_ok; then printf '\n\033[1;36m%s\033[0m\n\033[0;36m%s\033[0m\n' "$1" "$text" > /dev/tty
  else printf '\n\033[1;36m%s\033[0m\n\033[0;36m%s\033[0m\n' "$1" "$text" >&2; fi
  if [[ ! -e "$DEMO_NOPAUSE_FILE" ]] && _tty_ok; then
    local k=""; printf '\033[2m  [Enter] run   [c] stop pausing   [q] quit \033[0m' > /dev/tty
    read -r -n1 -s k < /dev/tty || true; printf '\n' > /dev/tty
    case "$k" in c|C) : > "$DEMO_NOPAUSE_FILE" ;; q|Q) kill -TERM "$$" ;; esac
  fi
  return 0
}
# demo_cmd <command...>: the same for a platform command (avn ...): show it, wait, run it.
demo_cmd() { demo_show "Aiven CLI" "$*"; "$@"; }

# --- Aiven: where are my services? -------------------------------------------------------------
svc_json()  { avn service get "$1" --json 2>/dev/null; }
svc_state() { svc_json "$1" | jq -r '.state // "MISSING"' 2>/dev/null || echo MISSING; }

# aiven_connect: read host, port, user and password of both services from the platform into the environment.
aiven_connect() {
  local pg ch
  pg="$(svc_json "$AVN_PG_NAME")" || die "Service '$AVN_PG_NAME' not found in project '$AVN_PROJECT'. Run scripts/01_provision.sh (or terraform apply)."
  ch="$(svc_json "$AVN_CH_NAME")" || die "Service '$AVN_CH_NAME' not found in project '$AVN_PROJECT'. Run scripts/01_provision.sh (or terraform apply)."
  [[ "$(jq -r .state <<<"$pg")" == RUNNING ]] || die "Service '$AVN_PG_NAME' is $(jq -r .state <<<"$pg"), not RUNNING. Wait: avn service wait $AVN_PG_NAME"
  [[ "$(jq -r .state <<<"$ch")" == RUNNING ]] || die "Service '$AVN_CH_NAME' is $(jq -r .state <<<"$ch"), not RUNNING. Wait: avn service wait $AVN_CH_NAME"
  PG_HOST="$(jq -r '.service_uri_params.host' <<<"$pg")";  PG_PORT="$(jq -r '.service_uri_params.port' <<<"$pg")"
  PG_USER="$(jq -r '.service_uri_params.user' <<<"$pg")";  PG_PASSWORD="$(jq -r '.service_uri_params.password' <<<"$pg")"
  PG_ADDR="${PG_HOST}:${PG_PORT}"   # how ClickHouse reaches PostgreSQL in the manual federation (same address the integrations use)
  # ClickHouse: the native protocol over TLS is the component called "clickhouse" (HTTPS is "clickhouse_https")
  CH_HOST="$(jq -r '[.components[]? | select(.component == "clickhouse" and (.route // "dynamic") == "dynamic") | .host][0] // .service_uri_params.host' <<<"$ch")"
  CH_PORT="$(jq -r '[.components[]? | select(.component == "clickhouse" and (.route // "dynamic") == "dynamic") | .port][0] // 9440' <<<"$ch")"
  CH_USER="$(jq -r '.service_uri_params.user // "avnadmin"' <<<"$ch")"
  CH_PASSWORD="$(jq -r '.service_uri_params.password // ([.users[]? | select(.username == "avnadmin") | .password][0])' <<<"$ch")"
  export PG_HOST PG_PORT PG_USER PG_PASSWORD PG_ADDR CH_HOST CH_PORT CH_USER CH_PASSWORD
  need "${CH_CLIENT%% *}"
}

# integration_id <type> <source service>: id of that integration into the ClickHouse service, empty if there is none.
# 'avn service integration-list' also lists every integration that COULD be created: those have enabled=false and the id
# "(integration not enabled)". Only enabled ones exist.
integration_id() {
  avn service integration-list "$AVN_CH_NAME" --json \
    | jq -r --arg t "$1" --arg s "$2" '[.[] | select(.integration_type == $t and .source_service == $s and .enabled == true) | .service_integration_id][0] // empty'
}
# integrations_enabled: the integrations that exist on the ClickHouse service, one per line (without the possible ones).
integrations_enabled() {
  avn service integration-list "$AVN_CH_NAME" --json \
    | jq -r '.[] | select(.enabled == true) | "  \(.integration_type)  \(.source_service // .source_endpoint_id) -> \(.dest_service // .dest_endpoint_id)  \(.service_integration_id)  \(if .active then "active" else "inactive" end)"'
}
# ensure_integration <type> <source service> [user-config-json]: create it unless it is already there (e.g. from Terraform).
ensure_integration() {
  local id; id="$(integration_id "$1" "$2")"
  if [[ -n "$id" ]]; then
    ok "integration $1 ($2 -> $AVN_CH_NAME) already exists: $id"
    if [[ "$(avn service integration-list "$AVN_CH_NAME" --json | jq -r --arg id "$id" '[.[] | select(.service_integration_id == $id) | .active][0]')" == false ]]; then
      warn "it is not active. If the next step waits in vain: DROP_INTEGRATIONS=yes scripts/99_cleanup.sh, then run this script again."
    fi
    return 0
  fi
  if [[ -n "${3:-}" ]]; then
    demo_cmd avn service integration-create -t "$1" -s "$2" -d "$AVN_CH_NAME" --user-config-json "$3"
  else
    demo_cmd avn service integration-create -t "$1" -s "$2" -d "$AVN_CH_NAME"
  fi
  ok "integration $1 created: $(integration_id "$1" "$2")"
}

# --- PostgreSQL (Aiven for PostgreSQL, TLS required) ---------------------------------------------
_pg_sql() {   # the SQL a psql call is going to run: -c strings and -f files
  local a prev="" out=""
  for a in "$@"; do
    case "$prev" in -c|--command) out+="$a"$'\n' ;; -f|--file) out+="$(cat "$a")"$'\n' ;; esac
    prev="$a"
  done
  printf '%s' "$out"
}
pgc() {
  local sql; sql="$(_pg_sql "$@")"
  if [[ "$DEMO" == full || " $* " != *" -tA "* ]]; then demo_show "PostgreSQL  ($AVN_PG_NAME / $PG_DB)" "$sql"; fi
  PGPASSWORD="$PG_PASSWORD" PGSSLMODE=require psql -X -q -v ON_ERROR_STOP=1 -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$PG_DB" "$@"
}
pgv() { if [[ "$DEMO" == full ]]; then pgc -tA -c "$1"; else _QUIET=1 pgc -tA -c "$1"; fi; }   # one value to stdout

# --- ClickHouse (Aiven for ClickHouse, native protocol over TLS) ---------------------------------
# Intentionally word-split: CH_CLIENT may be "clickhouse client" (one binary) or "clickhouse-client".
_ch() {
  # shellcheck disable=SC2086
  $CH_CLIENT --host "$CH_HOST" --port "$CH_PORT" --user "$CH_USER" --password "$CH_PASSWORD" --secure "$@" \
    2> >(grep -v -E 'Unknown settings?: .*skipping' >&2)   # Aiven adds a server setting newer clients do not know: harmless
}
chc() {
  local q="" prev="" a stdin_data="" have_stdin=no
  for a in "$@"; do [[ "$prev" == --query || "$prev" == -q ]] && q="$a"; prev="$a"; done
  if [[ -z "$q" && ! -t 0 ]]; then stdin_data="$(cat)"; have_stdin=yes; q="$stdin_data"; fi
  demo_show "ClickHouse  ($AVN_CH_NAME)" "$q"
  if [[ "$have_stdin" == yes ]]; then printf '%s\n' "$stdin_data" | _ch "$@"; else _ch "$@"; fi
}
chq() { chc --multiquery --query "$1"; }              # run SQL, print result
chv() { if [[ "$DEMO" == full ]]; then chc --format TSVRaw --query "$1"; else _QUIET=1 chc --format TSVRaw --query "$1"; fi; }   # one value to stdout
# render: fill ${VAR} placeholders of a SQL template from the environment, nothing else.
# shellcheck disable=SC2016  # the variable names are for envsubst, not for the shell
render() { envsubst '${CH_DB} ${PG_ADDR} ${PG_DB} ${PG_SCHEMA} ${PG_RO_USER} ${PG_RO_PASSWORD} ${CRED_COLLECTION} ${INTEGRATION_DB} ${KAFKA_DB}' < "$1"; }
chfile() { render "$1" | chc --multiquery; }          # run a SQL template file

# check <description> <expected> <actual>: compare two values and say so
check() {
  if [[ "$2" == "$3" ]]; then ok "$1: $2"; else die "$1: expected $2, got $3"; fi
}

# wait_for <seconds> <description> '<shell expression>': poll until the expression succeeds. It is evaluated in the
# current shell, so helper functions (chv, pgv, avn ...) are available. Quote the expression with single quotes.
wait_for() {
  local t="$1" what="$2" expr="$3" i
  for ((i = 0; i < t; i++)); do if _QUIET=1 eval "$expr" >/dev/null 2>&1; then ok "$what"; return 0; fi; sleep 1; done
  die "timeout after ${t}s: $what"
}

# ch_db_exists <database>, ch_table_exists <database> <table>: for waiting on objects that an integration creates
ch_db_exists()    { [[ "$(chv "SELECT count() FROM system.databases WHERE name = '$1'")" == 1 ]]; }
ch_table_exists() { [[ "$(chv "SELECT count() FROM system.tables WHERE database = '$1' AND name = '$2'")" == 1 ]]; }

# sum(liters) as an integer number of deciliters, so PostgreSQL (numeric) and ClickHouse (Float64) print the same text
sum_pg() { pgv 'SELECT round(sum(liters)::numeric * 10)::bigint FROM beer_sales'; }
sum_ch() { chv "SELECT toInt64(round(sum(liters) * 10)) FROM $1"; }   # sum_ch <table>
rows_pg() { pgv 'SELECT count(*) FROM beer_sales'; }
