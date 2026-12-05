# Demo flow for the webinar

A run sheet for showing this repository live, in webinar order. Everything below assumes `.env` is filled and you are logged in
(`avn user login`). Timings are for 200,000 rows; the two services need 5 to 10 minutes to start, so create them before the session.

## Before the session

```bash
scripts/01_provision.sh        # or: cd terraform && terraform apply  (then PROVISION=no for run_all.sh)
scripts/02_seed.sh
scripts/run_all.sh             # one full dry run: every check has to be green
scripts/99_cleanup.sh          # drops the ClickHouse database again, keeps services, data and integrations
DROP_INTEGRATIONS=yes scripts/99_cleanup.sh   # only if you want to create the integrations live
```

Open three things: a terminal in this repository, the Aiven Console on the ClickHouse service (the Integrations page, the list of
databases and tables, the query editor), and the slides. The console is half of the demo: every integration the scripts create
shows up there, and the databases appear while the audience watches.

## Live

| Step | Command | What the audience should take away |
|---|---|---|
| 1 | `DEMO=yes scripts/10_path1_csv.sh` | The caveman way between two managed services: no host name typed, TLS on, and still stale after five new rows. |
| 2 | `DEMO=yes scripts/20_path2_integration_database.sh` | The Aiven way: one `avn` command (show the same click in the console) and the whole PostgreSQL schema is a ClickHouse database. |
| 3 | `DEMO=yes scripts/21_path2_managed_credentials.sh` | One more integration, one level down: your own table definition, the connection details stay with Aiven as a named collection. |
| 4 (optional) | `DEMO=yes scripts/22_path2_manual_federation.sh` | The same by hand with a read-only role: host, user and password in the DDL. This is what steps 2 and 3 carry for you. |
| 5 | `DEMO=yes scripts/30_path3_refreshable_mv.sh` | ClickHouse keeps its own copy, on its own schedule. You wrote MergeTree, Aiven made it ReplicatedMergeTree. |
| 6 | `scripts/60_race.sh` | Same SQL, both services. ClickHouse wins the scans, PostgreSQL wins the point lookup. Nobody is replaced. |
| 7 (optional) | `DEMO=yes scripts/40_path4_kafka_cdc.sh` | Row-by-row streaming: Kafka, Kafka Connect and Debezium are services, the Kafka table in ClickHouse is an integration. Start the Kafka service before the session. |

In demo mode every statement and every `avn` command is printed first and waits for a key: Enter runs it, `c` stops pausing, `q` quits.
The password of the read-only role is shown as `[HIDDEN]`.

## If something goes wrong on stage

- A check fails after an integration was created: the object can take a moment to appear. Run the script again, it continues where it was.
- The ClickHouse client cannot connect by hand: do not assume a port. The scripts read the native TLS port from the service
  (`avn service get beer-clickhouse --json`, component `clickhouse`). The query editor in the Aiven Console needs no port at all.
- The race looks odd: with only 200,000 rows and a network round trip in both numbers, small queries are dominated by latency.
  Use `ROWS=2000000 scripts/02_seed.sh` on an empty table before the session for a clearer picture.

## After the session

```bash
TERMINATE=yes scripts/99_cleanup.sh    # or terraform destroy, if Terraform created the services
```
