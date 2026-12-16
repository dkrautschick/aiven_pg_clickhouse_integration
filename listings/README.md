# Listings: every step as a copy-paste snippet

The same steps as the scripts, taken apart: one file per step, no `00_lib.sh`, no `.env`, nothing running in the background.
Copy a block into your own `psql`, your own `clickhouse client` (or the query editor of the Aiven Console) or your shell.

- **Names.** The listings use the names the demo uses by default: services `beer-pg`, `beer-clickhouse`, `beer-kafka`,
  PostgreSQL database `defaultdb`, schema `public`, ClickHouse database `beer`. If yours differ, replace them.
- **Placeholders.** What only you know is in angle brackets: `<AVN_PROJECT>`, `<AVN_CLOUD>`, `<PG_HOST>:<PG_PORT>`,
  `<PG_RO_PASSWORD>`, `<ID>`, `<INTEGRATION_ID>`, `<API_TOKEN>`.
- **Where to run.** `.sh` files are shell snippets (Aiven CLI, `psql`, `clickhouse client`), not scripts to execute as a whole.
  `*_pg_*.sql` goes to PostgreSQL, `*_ch_*.sql` to ClickHouse.
- **Where they come from.** The SQL listings that have a twin in `sql/` are generated from it by `scripts/build_listings.sh`,
  so they are exactly the statements the scripts run. Everything else is written by hand.

| Step | Listing | Run in | What it does |
|---|---|---|---|
| Setup | `00_services.sh` | shell | log in, create the two services |
| | `00_connect.sh` | shell | read host, port and password from the platform; open `psql` and `clickhouse client` |
| | `00_pg_schema.sql`, `01_pg_seed.sql` | PostgreSQL | the table `beer_sales` and 200,000 rows (`psql -v rows=200000 -f ...`) |
| | `02_ch_schema.sql` | ClickHouse | the database `beer` |
| | `03_ch_first_steps.sql` | ClickHouse | a first table, a first insert, and what Aiven makes of `MergeTree` |
| | `05_pg_change_rows.sql` | PostgreSQL | insert, update, delete: to watch how each path sees a change |
| Path 1 | `10_csv_export.sh`, `10_ch_p1_csv.sql`, `10_csv_import.sh` | shell, ClickHouse, shell | CSV out, CSV in |
| Path 2 | `20_integration_database.sh`, `20_ch_p2_integration_db.sql` | shell, ClickHouse | integration `clickhouse_postgresql`: the whole schema as a database |
| | `21_integration_credentials.sh`, `21_ch_p2_credentials_function.sql`, `22_ch_p2_credentials_engine.sql` | shell, ClickHouse | integration `clickhouse_credentials`: your own table, no secret in SQL |
| | `01_pg_readonly_role.sql`, `23_ch_p2_manual_function.sql`, `24_ch_p2_manual_engine.sql` | PostgreSQL, ClickHouse | by hand: your own role, host and password in the statement |
| Path 3 | `30_ch_p3_refreshable.sql`, `31_ch_p3_status.sql`, `32_ch_p3_refresh_now.sql` | ClickHouse | a local copy that ClickHouse refreshes on a schedule |
| Path 4 | `40_kafka_cdc.sh` | shell | Kafka, topic, Debezium connector, integration `clickhouse_kafka` |
| | `40_ch_p4_cdc_target.sql`, `41_ch_p4_check.sql` | ClickHouse | target table, consumer view, current view; then look at the versions of a row |
| | `41_pg_p4_slot.sql` | PostgreSQL | the replication slot and publication of Debezium |
| Path 5 | `50_native_cdc.sh` (or `50_native_cdc_api.sh`) | shell | native CDC: the destination database, then one integration (limited availability) |
| | `50_ch_p5_native_cdc.sql`, `51_ch_p5_versions.sql` | ClickHouse | the replicated tables, the current view, the history of a row |
| | `51_pg_p5_slots.sql` | PostgreSQL | the slots and the publication native CDC created |
| Race | `60_race_pg.sql`, `60_race_ch.sql` | PostgreSQL, ClickHouse | the same seven queries on both sides (needs path 3) |
| Views | `70_ch_mv_incremental.sql`, `71_ch_mv_aggregate_states.sql` | ClickHouse | materialized views: a roll-up on INSERT, then aggregate states |
| End | `90_cleanup.sh` | shell | integrations first, then the services |
| All | `aiven_cli.sh` | shell | every platform command of the demo on one page |

Order matters where a step builds on another: path 3 reads the database from path 2 (`20_...`), the race reads the copy from
path 3, `71_...` needs the table from `70_...`.

What is checked: the PostgreSQL listings ran against a local PostgreSQL 16, the shell listings were checked for syntax and
their `jq` expressions with sample data. None of the listings has run against Aiven as a listing; the generated SQL files are
the statements the scripts run. The two materialized view listings (`70_...`, `71_...`) are not run at all and follow the
ClickHouse documentation.
