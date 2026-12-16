# Path 1, step 2: CSV -> ClickHouse (the table from 10_ch_p1_csv.sql). best_effort parses PostgreSQL's "2026-10-31 12:00:00.123456+00".
# Needs the variables from 00_connect.sh.
clickhouse client --host "$CH_HOST" --port "$CH_PORT" --user avnadmin --password "$CH_PASSWORD" --secure \
  --date_time_input_format=best_effort \
  --query "INSERT INTO beer.p1_csv FORMAT CSVWithNames" < beer_sales.csv

# The same number on both sides, until the next INSERT in PostgreSQL: nothing keeps the copy in sync.
psql "$PG_URI" -tAc "SELECT count(*) FROM beer_sales"
clickhouse client --host "$CH_HOST" --port "$CH_PORT" --user avnadmin --password "$CH_PASSWORD" --secure \
  --query "SELECT count() FROM beer.p1_csv"
