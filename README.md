# Stop torturing PostgreSQL, the Aiven edition

Companion repository for the Aiven webinar *"Stop Torturing PostgreSQL: Why Your PostgreSQL Database Needs a ClickHouse Sidekick"*
(16 December 2026).

Aiven for PostgreSQL stays the source of truth. Aiven for ClickHouse takes the analytical scans that make the elephant sweat. The
open question is how the data gets from A to B, and on Aiven the answer is mostly **an integration**: one command, one click in the
Aiven Console or one Terraform resource, and the platform does the wiring. That goes all the way up to **native CDC**: one
integration replicates PostgreSQL tables into ClickHouse straight from the WAL, with no Kafka and no Debezium to run. This
repository shows every path of the webinar on the Aiven platform. There is no Docker and no server to install; the only things on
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
| 5. **Native CDC**, the lazy way | integration `postgresql_clickhouse_cdc` (limited availability: talk to an Aiven Solution Architect) | pick the tables: one `avn` command, one click or one API call | the initial copy, then every change from the WAL about 10 seconds later; a table and a view with the current state per source table | `50_path5_native_cdc.sh` |

Around the paths: `01_provision.sh` (two services), `02_seed.sh` (table, read-only role, rows), `60_race.sh` (the same SELECTs
against both services, in milliseconds), `99_cleanup.sh`.

## Native CDC on Aiven: the pipeline as one integration

Path 4 is real streaming, and it is three services, a connector config and a materialized view. Path 5 is the same idea with
nothing to assemble: Aiven reads the PostgreSQL WAL and writes to ClickHouse itself.

```bash
scripts/50_path5_native_cdc.sh       # or, by hand:
avn service integration-create -t postgresql_clickhouse_cdc -s beer-pg -d beer-clickhouse \
  --user-config-json '{"pipelines":[{"source_database":"defaultdb","destination_database":"beer_cdc","tables":[{"schema":"public","table":"beer_sales"}]}]}'
```

In the Aiven Console it is PostgreSQL service > Integrations > **Replicate to ClickHouse (CDC)**; the raw API call is in
[`listings/50_native_cdc_api.sh`](listings/50_native_cdc_api.sh). What appears in ClickHouse, without a line of DDL:

```sql
SHOW TABLES FROM beer_cdc;
--   public_beer__sales            every version of every row (ReplicatedReplacingMergeTree, sorted by the primary key)
--   public_beer__sales__current   a view: one row per primary key, deleted rows hidden

SELECT country, round(sum(liters)) AS liters FROM beer_cdc.public_beer__sales__current GROUP BY country ORDER BY liters DESC;
```

| | Path 2: integration database | Path 4: Kafka CDC | Path 5: native CDC |
|---|---|---|---|
| Where the data is when you query | in PostgreSQL, fetched per query | in ClickHouse | in ClickHouse |
| Behind PostgreSQL by | nothing, it is live | less than a second | about 10 seconds (changes are written in batches) |
| Services | two | three (Kafka with Kafka Connect) | two |
| You write | nothing | a connector config, a target table, a materialized view | nothing |
| Updates and deletes | seen live | your `ReplacingMergeTree` and your `FINAL` | the `__current` view does it |
| Use it when | you explore, or join small tables | other consumers need the events too, or you need sub-second | you want the tables in ClickHouse and nothing to operate |

What to know before you rely on it, all from the
[documentation](https://aiven.io/docs/products/clickhouse/howto/replicate-postgresql-cdc):

- **Limited availability, and a conversation first.** Aiven enables native CDC per project after a conversation with an Aiven
  Solution Architect: ask your Aiven account team or [Aiven sales](https://aiven.io/contact) to set one up.
  `avn service integration-types-list | grep cdc` tells you whether the project has it. The script skips itself with a notice
  when it has not (`NATIVE_CDC=auto`, the default); `NATIVE_CDC=yes` tries anyway, `NATIVE_CDC=no` skips.
- **Create the destination database first.** The integration does not create it, and it does not complain either: with a missing
  database it reported `running` and `OK` while ClickHouse logged `Database ... does not exist` every few seconds and PostgreSQL
  got neither a slot nor a publication (seen on 14 Dec 2026, see [Test status](#test-status-honestly)). The script creates the
  database before the integration; in the console, create it on the ClickHouse service before you start the wizard.
- Aiven for PostgreSQL to Aiven for ClickHouse in the same project, ClickHouse on a Startup plan or higher, a primary key on
  every table, 1 to 400 tables per integration, one CDC integration per pair of services.
- Table names: `<schema>_<table>`, and every underscore inside a name is doubled (`public.beer_sales` becomes `public_beer__sales`).
  The base table carries `_etl_version` and `_etl_deleted`; read the `__current` view.
- No column selection, no own sorting key, no pause: replication stops when the integration is removed. A stalled pipeline keeps
  WAL on PostgreSQL, so watch "WAL held" in the Replications view of the console.
- Adding or dropping a column follows automatically; renaming a column or changing a type stops that table until it is resynchronized.

## Federation on Aiven: one integration, or as much control as you want

The same live read of Aiven for PostgreSQL from Aiven for ClickHouse, three times. Start at the top; go down a level only when
you need what that level adds.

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
for exploration and joins against small tables, rough at scale. Paths 3 and 5 add the local copy.

## Prerequisites

- An Aiven account and a project. The services cost money while they run; see [Cost](#cost).
- The [Aiven CLI](https://aiven.io/docs/tools/cli): `pip install aiven-client`, then `avn user login`.
- `psql` (any recent PostgreSQL client package), `jq`, `envsubst` (package `gettext-base` on Debian/Ubuntu, `gettext` elsewhere).
- A ClickHouse client, and only the client: see
  [Connect to Aiven for ClickHouse with clickhouse-client](https://aiven.io/docs/products/clickhouse/howto/connect-with-clickhouse-cli).
  The scripts call whatever `CH_CLIENT` in `.env` says: `clickhouse client` (the default), `clickhouse-client`, or the container
  from the Aiven documentation, `CH_CLIENT="docker run -i --rm clickhouse/clickhouse-server clickhouse-client"`.
- For path 5: CDC access for the project (limited availability: a conversation with an Aiven Solution Architect comes first, see above).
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
scripts/50_path5_native_cdc.sh       # path 5: native CDC, one integration, changes arrive about 10 seconds later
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
DEMO=yes scripts/50_path5_native_cdc.sh             # the same for a single script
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
clean-ups: what `terraform apply` created, `terraform destroy` removes. Native CDC is not in the Terraform files: its
documentation covers the console and the API, so the script creates it.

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
- **Native CDC needs no SQL at all.** `postgresql_clickhouse_cdc` creates the publication and the replication slot in PostgreSQL,
  the tables and the `__current` views in ClickHouse, and keeps them in step.
- **`postgresql()` and `ENGINE = PostgreSQL` work in SQL**
  ([supported table functions](https://aiven.io/docs/products/clickhouse/reference/supported-table-functions)), with a named
  collection from `clickhouse_credentials` or with your own credentials.
- **The integration database is read and write.** It connects as the main PostgreSQL user, so an `INSERT` into
  `` `service_beer-pg_defaultdb_public`.beer_sales `` lands in PostgreSQL
  ([integrate PostgreSQL](https://aiven.io/docs/products/clickhouse/howto/integrate-postgresql)). The demo only reads.
- **Dashes in names need backticks**: `` `service_beer-pg_defaultdb_public` ``, `` `service_beer-pg` ``.
- **Topics are not auto-created** on Aiven for Apache Kafka by default, so path 4 creates `cdc.public.beer_sales` explicitly.

## Listings: every step as a copy-paste snippet

[`listings/`](listings/README.md) holds the same steps taken apart, one file per step, with no dependency on `00_lib.sh` or `.env`:
the Aiven CLI commands, the `psql` and `clickhouse client` calls and every SQL statement, in the order of the paths. They use the
default names of the demo (`beer-pg`, `beer-clickhouse`, database `beer`) and `<PLACEHOLDERS>` only for what is yours alone
(project, cloud, host, password). The SQL listings with a twin in `sql/` are generated by `scripts/build_listings.sh`, so a listing
is exactly the statement the scripts run; the shell listings, the checks and the materialized view examples are written by hand.
Use them to try one step in your own `psql`, `clickhouse client` or the query editor of the Aiven Console, or to see what a script
does before you trust it. [`listings/README.md`](listings/README.md) has the table of contents.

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
| `50_path5_native_cdc.sh` | the project offers the integration type, primary key present, initial copy complete (rows and sum of liters), INSERT / UPDATE / DELETE each show up in the `__current` view |
| `60_race.sh` | identical row counts and sums before the race |
| `99_cleanup.sh` | warns about replication slots left behind (Debezium and native CDC); refuses to drop a table that native CDC still replicates |

## Test status, honestly

**Not yet run against Aiven as a whole.** The scripts were written from the Aiven documentation linked above, the help output
of the Aiven CLI (aiven-client 4.19.0; the source of 4.20.0 for the integration list), the Terraform provider documentation (`aiven_service_integration`,
`aiven_kafka_connector`) and the repository of the conference talk (see the last section), whose ClickHouse SQL for paths 1 to 3
and for the CDC transform of path 4 has run against a real ClickHouse.

What was run: `shellcheck` is clean, and `run_all.sh` passed with and without `WITH_KAFKA=yes`, with and without CDC access,
as did `99_cleanup.sh` with every option, against a local PostgreSQL 16 with TLS and stand-ins for the Aiven CLI and the
ClickHouse client. That covers the argument handling, the JSON parsing, the SQL templating, the PostgreSQL side and the logic of
the checks. It does not cover the ClickHouse SQL on Aiven, the timing of the integrations, the container form of `CH_CLIENT`, or
the Terraform configuration (not run through `terraform validate`).

What the first real run showed (15 Dec 2026, `20_path2_integration_database.sh` against Aiven):

- `avn service integration-list` also lists every integration that could be created, with `enabled: false` and the id
  `(integration not enabled)`. The scripts took such a row for an existing integration, skipped the creation and then waited
  in vain for the database. Fixed: only rows with `enabled: true` count. The stand-in for the Aiven CLI did not return such
  rows, which is why the local runs passed.

What was checked against Aiven (14 Dec 2026, a project with CDC access, PostgreSQL 18.7 and ClickHouse 26.3, read-only
through the Aiven API, on an existing native CDC integration that was not created by these scripts):

- The project lists the integration type `postgresql_clickhouse_cdc` once CDC access is enabled, and did not before. That is
  the test `50_path5_native_cdc.sh` uses to decide whether to run.
- The stored configuration of the integration has the shape the script sends (`pipelines` with `source_database`,
  `destination_database` and `tables`); Aiven adds a `pipeline_key` to it.
- The destination database has to exist before the integration. With a missing database the integration reported `running`
  and `OK`, ClickHouse logged `Database ... does not exist (UNKNOWN_DATABASE)` every 5 seconds, and PostgreSQL had neither a
  replication slot nor a publication. So: do not trust the status alone, look for the table in ClickHouse.

Not checked yet on Aiven: everything native CDC does after that (names of table and view, the extra columns, the engine, how
long the initial copy and a change take, slot and publication on PostgreSQL), and paths 1 to 4.

Most likely to need a second look on the first real run:

- **Path 5, native CDC.** The documentation shows the console and the API; the script creates the integration with
  `avn service integration-create`, which posts to the same endpoint. It creates the destination database first, which is
  required (see above). The names of the table, the view, the extra columns, the slot and the publication are taken
  from the documentation.
- The syntax of the named collection in `ENGINE = PostgreSQL(...)` (`sql/22_...`).
- A refreshable materialized view reading from the integration database (`sql/30_...`).
- The plan names (they differ between projects: `avn service plans -t clickhouse`), and how long an integration needs before its
  objects appear.

Issues welcome.

## Cost

Three services at most, all billed by the hour while they run: PostgreSQL `startup-4`, ClickHouse `startup-v2-16` and, for path 4
only, Kafka `business-4`. Native CDC runs inside the ClickHouse service and shares its CPU and memory.
`avn service plans -t <type> --cloud <cloud> --monthly` shows the prices for your project. An afternoon with the two databases is
a few euros; `TERMINATE=yes scripts/99_cleanup.sh` (or `terraform destroy`) ends it.

## Layout

```
scripts/     numbered bash scripts, all source scripts/00_lib.sh; run_all.sh for the tour, 99_cleanup.sh to undo
sql/         templates with ${VAR} placeholders, filled at run time by the scripts (envsubst)
kafka/       path 4: the Debezium connector config and the table config of the clickhouse_kafka integration
listings/    every step as a copy-paste snippet, no scripts needed: see listings/README.md (SQL generated from sql/ by scripts/build_listings.sh)
terraform/   the services and integrations as code (main.tf), path 4 as an option (kafka.tf)
docs/        demo_flow.md: run sheet for showing this live
```

## Running it yourself: open source, on your own servers

PostgreSQL, ClickHouse, Apache Kafka and Debezium are open source, and so is the SQL in `sql/`: `postgresql()`,
`ENGINE = PostgreSQL`, the refreshable materialized view and the CDC transform also run on servers you operate yourself. What you
add in that case is what the integrations do here: the credentials or the named collection, a
`CREATE DATABASE ... ENGINE = PostgreSQL`, the `ENGINE = Kafka` table, Kafka Connect with Debezium, and TLS, replication, upgrades
and backups for all of it. Path 5 has no counterpart there: it is a service of the platform.

The repository of the conference talk, [pg_clickhouse_integration](https://github.com/dkrautschick/pg_clickhouse_integration),
does exactly that on Docker or a local installation. It also covers what needs a PostgreSQL you run yourself, such as the
`pg_clickhouse` extension (PostgreSQL queries ClickHouse), which is not in the
[extension list of Aiven for PostgreSQL](https://aiven.io/docs/products/postgresql/reference/list-of-extensions).

## License

MIT. Use, copy, break, improve. Drink responsibly.
