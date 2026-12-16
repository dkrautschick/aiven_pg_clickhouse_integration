# Connection details, read from the platform once per shell session. The shell listings after this one use these variables.
export PG_URI="$(avn service get beer-pg --format '{service_uri}')"
CH_JSON="$(avn service get beer-clickhouse --json)"
# ClickHouse: the native protocol over TLS is the component called "clickhouse"
export CH_HOST="$(jq -r '[.components[] | select(.component == "clickhouse" and (.route // "dynamic") == "dynamic") | .host][0]' <<<"$CH_JSON")"
export CH_PORT="$(jq -r '[.components[] | select(.component == "clickhouse" and (.route // "dynamic") == "dynamic") | .port][0]' <<<"$CH_JSON")"
export CH_PASSWORD="$(jq -r '.service_uri_params.password // ([.users[]? | select(.username == "avnadmin") | .password][0])' <<<"$CH_JSON")"

# PostgreSQL: an interactive session, or one listing
psql "$PG_URI"
psql "$PG_URI" -f listings/00_pg_schema.sql

# ClickHouse: an interactive session, or one listing
clickhouse client --host "$CH_HOST" --port "$CH_PORT" --user avnadmin --password "$CH_PASSWORD" --secure
clickhouse client --host "$CH_HOST" --port "$CH_PORT" --user avnadmin --password "$CH_PASSWORD" --secure \
  --multiquery < listings/02_ch_schema.sql

# No ClickHouse client installed? Paste the ClickHouse listings into the query editor of the Aiven Console instead.
# Newer clients may print "Unknown settings: allow_non_default_profile, skipping": Aiven adds a server setting of its own. Harmless.
