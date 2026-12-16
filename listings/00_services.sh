# Two managed services. Run in your shell; needs the Aiven CLI (pip install aiven-client) and jq.
# <AVN_PROJECT> and <AVN_CLOUD> are yours (for example google-europe-west1). Every listing uses these two service names.
avn user login                                          # or: export AIVEN_AUTH_TOKEN=<token>
export AIVEN_PROJECT=<AVN_PROJECT>                      # the CLI reads this, so no --project on every call

avn service plans -t clickhouse --cloud <AVN_CLOUD>     # which plans does my project offer?
avn service create beer-pg         -t pg         --plan startup-4     --cloud <AVN_CLOUD>
avn service create beer-clickhouse -t clickhouse --plan startup-v2-16 --cloud <AVN_CLOUD>
avn service wait beer-pg beer-clickhouse                # a few minutes
