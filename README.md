# Stop torturing PostgreSQL, the Aiven edition

Companion repository for the Aiven webinar *"Stop Torturing PostgreSQL: Why Your PostgreSQL Database Needs a ClickHouse Sidekick"*
(16 December 2026).

Aiven for PostgreSQL stays the source of truth. Aiven for ClickHouse takes the analytical scans that make the elephant sweat. The
open question is how the data gets from A to B, and on Aiven the answer is mostly **an integration**: one command, one click in the
Aiven Console or one Terraform resource, and the platform does the wiring. This repository shows every path of the webinar on the
Aiven platform, with Aiven for Apache Kafka for real streaming. There is no Docker and no server to install; the only things on
your laptop are clients.

The demo table is `beer_sales` (who sold how many liters of which beer where), because every example database should contain at
least one Trappist.

## The paths, on Aiven

| Path | On Aiven | You do | Aiven does | Script |
|---|---|---|---|---|
| 1. The caveman way | CSV between two managed services | `\copy` out, `INSERT ... FORMAT CSVWithNames` in | runs both services, hands out the connection details, TLS always on | `10_path1_csv.sh` |
| 2. Query federation, **the Aiven way** | integration `clickhouse_postgresql` | one `avn` command (or a click, or one Terraform resource) | creates the database `service_<pg service>_<database>_<schema>` with every table of the schema | `20_path2_integration_database.sh` |
| 2. Federation with **managed credentials** | integration `clickhouse_credentials` | your own table definition, with a named collection instead of secrets | stores and maintains the connection details as `service_<pg service>` | `21_path2_managed_credentials.sh` |
| 2. Federation **by hand** | plain SQL on Aiven for ClickHouse | the SQL, including host, port, a role of your own and its password | runs both services | `22_path2_manual_federation.sh` |
| 3. Refreshable materialized view | a local, replicated copy fed from the integration database | `CREATE MATERIALIZED VIEW ... REFRESH EVERY ...` | replicates the copy across the nodes of the service | `30_path3_refreshable_mv.sh` |
| 4. Kafka CDC | Aiven for Apache Kafka with Kafka Connect, Debezium connector, integration `clickhouse_kafka` | the connector config and one materialized view | runs Kafka, Kafka Connect and Debezium, creates the Kafka table in ClickHouse | `40_path4_kafka_cdc.sh` (opt-in) |
| Outlook | native CDC, integration `postgresql_clickhouse_cdc` | one API call | everything, about 10 seconds behind | [`listings/50_native_cdc_api.sh`](listings/50_native_cdc_api.sh) (limited availability, listing only) |

Around the paths: `01_provision.sh` (two services), `02_seed.sh` (table, read-only role, rows), `60_race.sh` (the same SELECTs
against both services, in milliseconds), `99_cleanup.sh`.

## Federation on Aiven: one integration, or as much control as you want

This is the heart of the demo: the same live read of Aiven for PostgreSQL from Aiven for ClickHouse, three times. Start at the
top; go down a level only when you need what that level adds.

```sql
-- 1. managed database: the integration clickhouse_postgresql keeps a whole database (sql/20_...)
SELECT count() FROM `service_beer-pg_defaultdb_public`.beer_sales;

-- 2. managed credentials: the integration clickhouse_credentials keeps a named collection (sql/21_..., sql/22_...)
SELECT count() FROM postgresql(`service_beer-pg`, database = 'defaultdb', table = 'beer_sales', schema = 'public');

-- 3. by hand: you bring host, port, user and password (sql/23_..., sql/24_...)
SELECT count() FROM postgresql('beer-pg-myproject.aivencloud.com:12345', 'defaultdb', 'beer_sales', 'ch_reader', '<password>', 'public');
```

| | Managed database | Managed credentials | By hand |
|---|---|---|---|
| Set up with | `avn service integration-create -t clickhouse_postgresql` | `avn service integration-create -t clickhouse_credentials` | SQL only |
| Also available as | a click in the Aiven Console, `aiven_service_integration` in Terraform | a click in the Aiven Console, `aiven_service_integration` in Terraform | nothing to click |
| Credentials | not visible at all | in a named collection, kept by Aiven | in your SQL and DDL |
| Tables | every table of the schema, no DDL | one `CREATE TABLE` per table, your definition | one `CREATE TABLE` per table, your definition |
| Connects to PostgreSQL as | the main user of the service (read and write) | what Aiven stores for the service | the role you create, here a read-only one |
| Works against | Aiven for PostgreSQL, or an external PostgreSQL registered as an integration endpoint | Aiven for PostgreSQL, or an external PostgreSQL registered as an integration endpoint | any PostgreSQL the service can reach |
| Reach for it when | you want to explore, join, or feed path 3: the default | you want one table, fewer columns or another name, and still no secret in SQL | you want a role of your own, or want to see what the integrations do underneath |

All three are live and none of them copies data: every query is a round trip to PostgreSQL. That is path 2 in every flavor, great
for exploration and joins against small tables, rough at scale. Path 3 adds the local copy.

## Prerequisites

- An Aiven account and a project. The services cost money while they run; see [Cost](#cost).
- The [Aiven CLI](https://aiven.io/docs/tools/cli): `pip install aiven-client`, then `avn user login`.
- `psql` (any recent PostgreSQL client package), `jq`, `envsubst` (package `gettext-base` on Debian/Ubuntu, `gettext` elsewhere).
- A ClickHouse client, and only the client: see
  [Connect to Aiven for ClickHouse with clickhouse-client](https://aiven.io/docs/products/clickhouse/howto/connect-with-clickhouse-cli).
  The scripts call whatever `CH_CLIENT` in `.env` says: `clickhouse client` (the default), `clickhouse-client`, or the container
  from the Aiven documentation, `CH_CLIENT="docker run -i --rm clickhouse/clickhouse-server clickhouse-client"`.
- Optional: Terraform 1.3 or newer for [`terraform/`](terraform).

For a first look without any client: the query editor in the Aiven Console (on the ClickHouse service) runs the statements of
`sql/` once the `${...}` placeholders are filled in.

## Quick start

```bash
git clone https://github.com/dkrautschick/aiven_pg_clickhouse_integration && cd aiven_pg_clickhouse_integration
chmod +x scripts/*.sh                # GitHub's web upload drops the executable bits
cp .env.example .env                 # set AVN_PROJECT, everything else has a default
avn user login

scripts/01_provision.sh              # Aiven for PostgreSQL + Aiven for ClickHouse, 5 to 10 minutes the first time
scripts/02_seed.sh                   # table, read-only role, 200,000 rows; an empty ClickHouse database
scripts/10_path1_csv.sh              # path 1: COPY out, INSERT in, watch it go stale
scripts/20_path2_integration_database.sh   # path 2, the Aiven way: one integration, a whole database
scripts/21_path2_managed_credentials.sh    # path 2 with your own tables and a named collection that Aiven maintains
scripts/22_path2_manual_federation.sh      # path 2 by hand: table function and table engine, credentials in SQL
scripts/30_path3_refreshable_mv.sh   # path 3: a local copy that refreshes itself
scripts/60_race.sh                   # the same SELECTs, PostgreSQL versus ClickHouse

scripts/run_all.sh                   # everything above in one go; WITH_KAFKA=yes adds path 4
scripts/99_cleanup.sh                # the ClickHouse database; DROP_INTEGRATIONS=yes, DROP_PG=yes, TERMINATE=yes for more
```

Hosts, ports and passwords are never written to `.env`: every script asks the platform for them (`avn service get ... --json`).
The one exception is the password of the read-only role for the federation by hand, which `02_seed.sh` generates and appends to
`.env` (git-ignored).

### Demo mode: show the statement, pause, then run it

`run_all.sh` prints results and checks, which is what you want in a dry run and not what you want in a webinar. For that:

```bash
scripts/run_all.sh --demo                           # every statement and avn command is printed BEFORE it runs, and waits for a key
DEMO=yes scripts/20_path2_integration_database.sh   # the same for a single script
DEMO=full scripts/run_all.sh --demo                 # ... and also the one-value queries behind the checks
```

At each prompt: **Enter** runs it, **c** stops pausing for the rest of the run (statements are still printed), **q** quits.
Without a terminal nothing waits. The statements are the real ones, taken from the `sql/` templates after placeholder substitution;
the password of the read-only role is replaced by `[HIDDEN]` in what is shown. A run sheet for the session is in
[`docs/demo_flow.md`](docs/demo_flow.md).

### Path 4: Kafka CDC without running Kafka

```bash
scripts/02_seed.sh                   # if not done yet: the connector snapshots the existing rows
scripts/40_path4_kafka_cdc.sh        # Kafka service with Kafka Connect, topic, Debezium connector, integration, round trips
```

Opt-in because it adds a third service, and Kafka Connect on the Kafka nodes needs a Business or Premium plan (`AVN_KAFKA_PLAN`).
The pieces: Debezium runs as a connector on Aiven Kafka Connect ([`kafka/debezium-pg-connector.json`](kafka/debezium-pg-connector.json)),
the integration `clickhouse_kafka` turns the topic into the table `` `service_beer-kafka`.beer_cdc_queue ``
([`kafka/clickhouse-kafka-table.json`](kafka/clickhouse-kafka-table.json)), and
[`sql/40_ch_p4_cdc_target.sql`](sql/40_ch_p4_cdc_target.sql) parses the Debezium envelope into a
`ReplacingMergeTree(_version, _is_deleted)` table with `_version = source.lsn`. The view `beer.p4_current` is what an application reads.

### Native CDC: the outlook

Aiven also replicates PostgreSQL to ClickHouse straight from the WAL, with no Kafka and no Debezium (integration type
`postgresql_clickhouse_cdc`). It is in **limited availability**: a project needs CDC access from the Aiven account team. The API
call and the naming rules of the target tables are in [`listings/50_native_cdc_api.sh`](listings/50_native_cdc_api.sh); no script
runs it. Documentation: [Replicate PostgreSQL data to ClickHouse with CDC](https://aiven.io/docs/products/clickhouse/howto/replicate-postgresql-cdc).

### The same as code

```bash
cd terraform && cp terraform.tfvars.example terraform.tfvars    # set project_name
export AIVEN_TOKEN=<token>
terraform init && terraform apply     # two services, both integrations
cd .. && PROVISION=no scripts/run_all.sh
```

`main.tf` holds the two services and the two PostgreSQL integrations. `kafka.tf` (with `with_kafka = true`) adds Kafka with Kafka
Connect, the topic, the Debezium connector and the `clickhouse_kafka` integration; seed the table first, because the connector
needs it. The scripts find services and integrations by name, so Terraform and scripts work on the same objects. Do not mix the
clean-ups: what `terraform apply` created, `terraform destroy` removes.

## What Aiven does for you, and what that means for your SQL

- **Connection details come from the platform.** No host name, port or password is typed anywhere: the scripts read them with
  `avn service get`, the integrations do not need them at all.
- **TLS is always on.** Aiven for PostgreSQL accepts TLS connections only: `psql` gets `sslmode=require`, ClickHouse negotiates TLS
  on its own, the ClickHouse client connects with `--secure`.
- **`MergeTree` becomes `ReplicatedMergeTree`.** You write the plain engine, every node of the service gets the data.
  `30_path3_refreshable_mv.sh` prints the engine of the copy to show it.
- **Databases are replicated.** `CREATE DATABASE` in SQL creates `Replicated` databases
  ([supported database engines](https://aiven.io/docs/products/clickhouse/reference/supported-database-engines)): DDL reaches every
  node. A database with the PostgreSQL engine comes from the `clickhouse_postgresql` integration, not from SQL.
- **The Kafka table comes from an integration.** `clickhouse_kafka` creates and maintains it, brokers and credentials included
  ([supported table engines](https://aiven.io/docs/products/clickhouse/reference/supported-table-engines)); `ENGINE = Kafka` is not
  written in SQL. The materialized view on top of it is yours.
- **`postgresql()` and `ENGINE = PostgreSQL` work in SQL**
  ([supported table functions](https://aiven.io/docs/products/clickhouse/reference/supported-table-functions)), with a named
  collection from `clickhouse_credentials` or with your own credentials.
- **The integration database is read and write.** It connects as the main PostgreSQL user, so an `INSERT` into
  `` `service_beer-pg_defaultdb_public`.beer_sales `` lands in PostgreSQL
  ([integrate PostgreSQL](https://aiven.io/docs/products/clickhouse/howto/integrate-postgresql)). The demo only reads.
- **Dashes in names need backticks**: `` `service_beer-pg_defaultdb_public` ``, `` `service_beer-pg` ``.
- **Topics are not auto-created** on Aiven for Apache Kafka by default, so path 4 creates `cdc.public.beer_sales` explicitly.

## What each script double-checks

| Script | Checks |
|---|---|
| `01_provision.sh` | both services `RUNNING`, both answer a query |
| `02_seed.sh` | `wal_level`, read-only role exists, row count; prints the engine of the new ClickHouse database |
| `10_path1_csv.sh` | row count PostgreSQL = ClickHouse after the load; exactly the rows added afterwards are missing |
| `20_path2_integration_database.sh` | integration exists, the database appears, same row count, a new row is visible at once |
| `21_path2_managed_credentials.sh` | integration exists, the named collection answers, same row count as PostgreSQL |
| `22_path2_manual_federation.sh` | a row inserted in PostgreSQL is visible through the PostgreSQL engine immediately |
| `30_path3_refreshable_mv.sh` | row count and sum of liters equal after the first and after the next refresh |
| `40_path4_kafka_cdc.sh` | connector task `RUNNING`, slot present, snapshot complete, INSERT / UPDATE / DELETE each show up in the current view |
| `60_race.sh` | identical row counts and sums before the race |
| `99_cleanup.sh` | warns about an inactive replication slot left behind |

## Test status, honestly

**Not yet run against Aiven.** The scripts were written from the Aiven documentation linked above, the help output of the Aiven
CLI (aiven-client 4.19.0), the Terraform provider documentation (`aiven_service_integration`, `aiven_kafka_connector`) and the
repository of the conference talk (see the last section), whose ClickHouse SQL for paths 1 to 3 and for the CDC transform of
path 4 has run against a real ClickHouse.

What was run: `shellcheck` is clean, and `run_all.sh` passed with and without `WITH_KAFKA=yes`, back to back on the same data,
as did `99_cleanup.sh` with every option, against a local PostgreSQL 16 with TLS and stand-ins for the Aiven CLI and the
ClickHouse client. That covers the argument handling, the JSON parsing, the SQL templating, the PostgreSQL side and the logic of
the checks. It does not cover the ClickHouse SQL on Aiven, the timing of the integrations, the container form of `CH_CLIENT`, or
the Terraform configuration (not run through `terraform validate`).

Most likely to need a second look on the first real run: the syntax of the named collection in `ENGINE = PostgreSQL(...)`
(`sql/22_...`), a refreshable materialized view reading from the integration database (`sql/30_...`), the plan names (they differ
between projects: `avn service plans -t clickhouse`), and how long an integration needs before its objects appear. Issues welcome.

## Cost

Three services at most, all billed by the hour while they run: PostgreSQL `startup-4`, ClickHouse `startup-v2-16` and, for path 4
only, Kafka `business-4`. `avn service plans -t <type> --cloud <cloud> --monthly` shows the prices for your project. An afternoon
with the two databases is a few euros; `TERMINATE=yes scripts/99_cleanup.sh` (or `terraform destroy`) ends it.

## Layout

```
scripts/     numbered bash scripts, all source scripts/00_lib.sh; run_all.sh for the tour, 99_cleanup.sh to undo
sql/         templates with ${VAR} placeholders, filled at run time by the scripts (envsubst)
kafka/       path 4: the Debezium connector config and the table config of the clickhouse_kafka integration
listings/    aiven_cli.sh: every platform command to copy and paste; 50_native_cdc_api.sh: the native CDC call
terraform/   the services and integrations as code (main.tf), path 4 as an option (kafka.tf)
docs/        demo_flow.md: run sheet for showing this live
```

## Running it yourself: open source, on your own servers

PostgreSQL, ClickHouse, Apache Kafka and Debezium are open source, and so is the SQL in `sql/`: `postgresql()`,
`ENGINE = PostgreSQL`, the refreshable materialized view and the CDC transform also run on servers you operate yourself. What you
add in that case is what the integrations do here: the credentials or the named collection, a
`CREATE DATABASE ... ENGINE = PostgreSQL`, the `ENGINE = Kafka` table, Kafka Connect with Debezium, and TLS, replication, upgrades
and backups for all of it.

The repository of the conference talk, [pg_clickhouse_integration](https://github.com/dkrautschick/pg_clickhouse_integration),
does exactly that on Docker or a local installation. It also covers what needs a PostgreSQL you run yourself, such as the
`pg_clickhouse` extension (PostgreSQL queries ClickHouse), which is not in the
[extension list of Aiven for PostgreSQL](https://aiven.io/docs/products/postgresql/reference/list-of-extensions).

## License

MIT. Use, copy, break, improve. Drink responsibly.
