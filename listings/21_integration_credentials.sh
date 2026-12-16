# Path 2 with managed credentials: one integration, and ClickHouse has the named collection service_beer-pg
# (host, port, user and password of the PostgreSQL service). No table is created: you bring your own definition.
avn service integration-create -t clickhouse_credentials -s beer-pg -d beer-clickhouse

# Then, in ClickHouse: 21_ch_p2_credentials_function.sql (ad hoc) and 22_ch_p2_credentials_engine.sql (a table of your own).
# For the version with your own role and the password in the statement: 01_pg_readonly_role.sql, then 23_... and 24_...
