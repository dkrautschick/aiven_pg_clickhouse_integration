#!/usr/bin/env bash
# The race: the same SELECTs against Aiven for PostgreSQL (the table) and Aiven for ClickHouse (the local copy of path 3).
# A first impression, not a lab benchmark: two small managed services, default settings, warm caches, best of RACE_ROUNDS runs,
# measured by the clients themselves (psql \timing, clickhouse-client --time), so the network round trip is in both numbers.
# Double-checks: identical row counts and identical sums before the race.
source "$(dirname "${BASH_SOURCE[0]}")/00_lib.sh"
aiven_connect
ch_table_exists "$CH_DB" p3_copy || die "No local copy ${CH_DB}.p3_copy: run scripts/30_path3_refreshable_mv.sh first."

log "The race: make sure both sides hold the same data"
chq "SYSTEM REFRESH VIEW ${CH_DB}.p3_refresh; SYSTEM WAIT VIEW ${CH_DB}.p3_refresh"
check "rows" "$(rows_pg)" "$(chv "SELECT count() FROM ${CH_DB}.p3_copy")"
check "sum of liters (in dl)" "$(sum_pg)" "$(sum_ch "${CH_DB}.p3_copy")"
echo "size on disk: PostgreSQL table $(pgv "SELECT pg_size_pretty(pg_table_size('beer_sales'))") + indexes $(pgv "SELECT pg_size_pretty(pg_indexes_size('beer_sales'))") | ClickHouse $(chv "SELECT formatReadableSize(sum(bytes_on_disk)) FROM system.parts WHERE database = '${CH_DB}' AND table = 'p3_copy' AND active")"

D30="$(date -d '30 days ago' +%F 2>/dev/null || date -v-30d +%F)"; MID="$(pgv 'SELECT (min(id) + max(id)) / 2 FROM beer_sales')"
NAMES=("count rows" "sum and avg" "top 5 countries" "revenue per month" "DE, last 30 days" "top 5 customers" "point lookup by id")
SQLS=(
"SELECT count(*) FROM beer_sales"
"SELECT sum(liters), avg(price_eur) FROM beer_sales"
"SELECT country, count(*) AS sales, round(sum(liters)) AS liters FROM beer_sales GROUP BY country ORDER BY liters DESC LIMIT 5"
"SELECT date_trunc('month', sold_at) AS month, round(sum(price_eur)) AS revenue FROM beer_sales GROUP BY month ORDER BY month"
"SELECT beer_name, round(sum(liters)) AS liters FROM beer_sales WHERE country = 'DE' AND sold_at >= '$D30' GROUP BY beer_name ORDER BY liters DESC LIMIT 5"
"SELECT customer_id, count(*) AS orders, round(sum(price_eur)) AS spent FROM beer_sales GROUP BY customer_id ORDER BY orders DESC, customer_id LIMIT 5"
"SELECT * FROM beer_sales WHERE id = $MID")

time_pg() { # best of RACE_ROUNDS after one warm-up, from psql's own \timing
  { printf '\\timing on\n'; for _ in $(seq 0 "$RACE_ROUNDS"); do printf '%s;\n' "$1"; done; } |
    PGPASSWORD="$PG_PASSWORD" PGSSLMODE=require psql -X -q -h "$PG_HOST" -p "$PG_PORT" -U "$PG_USER" -d "$PG_DB" -o /dev/null 2>&1 |
    grep -oE 'Time: [0-9.]+' | tail -n "$RACE_ROUNDS" | awk '{print $2}' | sort -n | head -n1
}
time_ch() { # same for clickhouse-client --time (seconds, converted to ms); only the table name differs
  local sql="${1//beer_sales/p3_copy}" q="" i; for i in $(seq 0 "$RACE_ROUNDS"); do q="$q$sql FORMAT Null;"$'\n'; done
  _QUIET=1 chc --database "$CH_DB" --multiquery --time --query "$q" 2>&1 >/dev/null |
    grep -E '^[0-9]+(\.[0-9]+)?$' | tail -n "$RACE_ROUNDS" | sort -n | head -n1 | awk '{printf "%.3f", $1 * 1000}'
}
fmt() { awk -v v="$1" 'BEGIN { if (v < 10) printf "%.2f ms", v; else if (v < 1000) printf "%.1f ms", v; else printf "%.0f ms", v }'; }

demo_show "The race: these SQL texts go to PostgreSQL (beer_sales) and to ClickHouse (p3_copy), otherwise unchanged" "$(printf '%s;\n' "${SQLS[@]}")"
log "The race (best of $RACE_ROUNDS, one warm-up run)"
mkdir -p "$REPO/results"; OUT="$REPO/results/race.csv"; echo "query,postgresql_ms,clickhouse_ms" > "$OUT"
printf '\n  %-3s %-20s %14s %14s   %s\n  %s\n' "#" "query" "PostgreSQL" "ClickHouse" "who wins" "---------------------------------------------------------------------------"
for i in "${!SQLS[@]}"; do
  p="$(time_pg "${SQLS[$i]}")"; c="$(time_ch "${SQLS[$i]}")"
  [[ -n "$p" && -n "$c" ]] || { printf '  %-3s %-20s (measurement failed)\n' "$((i + 1))" "${NAMES[$i]}"; continue; }
  v="$(awk -v p="$p" -v c="$c" 'BEGIN { if (c < 0.001) c = 0.001; if (p < 0.001) p = 0.001; if (c <= p) printf "ClickHouse %.1fx faster", p / c; else printf "PostgreSQL %.1fx faster", c / p }')"
  printf '  %-3s %-20s %14s %14s   %s\n' "$((i + 1))" "${NAMES[$i]}" "$(fmt "$p")" "$(fmt "$c")" "$v"
  echo "\"${NAMES[$i]}\",$p,$c" >> "$OUT"
done
echo; ok "numbers saved to $OUT"
warn "Same SQL text, default settings, warm caches. The point lookup is in on purpose: it is where PostgreSQL wins, and why it stays the source of truth."
