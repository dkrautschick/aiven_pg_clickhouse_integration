#!/usr/bin/env bash
# The tour: everything that needs only the two services, in webinar order.
#   scripts/run_all.sh            provision (if needed), seed, path 1, path 2 (integration, managed credentials, by hand), path 3,
#                                 path 5 (native CDC, if the project has CDC access), the race
#   scripts/run_all.sh --demo     demo mode: every statement and every avn command is shown BEFORE it runs and waits for a key
#                                 ([Enter] run, [c] stop pausing, [q] quit); also waits before each script.
#                                 The same works for a single script: DEMO=yes scripts/20_path2_integration_database.sh
#                                 (DEMO=full also shows the one-value queries behind the checks)
#   WITH_KAFKA=yes scripts/run_all.sh   adds path 4 (a third service: Aiven for Apache Kafka with Kafka Connect, Business plan)
#   NATIVE_CDC=no scripts/run_all.sh    skips path 5; NATIVE_CDC=yes insists on it (default auto: run it if the project offers it)
#   PROVISION=no scripts/run_all.sh     skips 01_provision.sh (the services already exist, e.g. from terraform apply)
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ "${1:-}" == "--demo" ]] && export DEMO="${DEMO:-yes}"
[[ "${DEMO:-no}" != no ]] && { DEMO_NOPAUSE_FILE="$(mktemp -u)"; export DEMO_NOPAUSE_FILE; trap 'rm -f "$DEMO_NOPAUSE_FILE"' EXIT; }
tty_ok() { if { : </dev/tty; } 2>/dev/null; then echo yes; else echo no; fi; }
steps=()
[[ "${PROVISION:-yes}" == "yes" ]] && steps+=(01_provision)
steps+=(02_seed 10_path1_csv 20_path2_integration_database 21_path2_managed_credentials 22_path2_manual_federation 30_path3_refreshable_mv)
[[ "${WITH_KAFKA:-no}" == "yes" ]] && steps+=(40_path4_kafka_cdc)
steps+=(50_path5_native_cdc 60_race)
for s in "${steps[@]}"; do
  if [[ "${DEMO:-no}" != no && ! -e "$DEMO_NOPAUSE_FILE" && "$(tty_ok)" == yes ]]; then
    printf '\n\033[1;35m>>> next: %s\033[0m   [Enter] go  [c] stop pausing  [q] quit ' "$s" > /dev/tty
    read -r -n1 -s k < /dev/tty || true; printf '\n' > /dev/tty
    case "${k:-}" in c|C) : > "$DEMO_NOPAUSE_FILE" ;; q|Q) exit 130 ;; esac
  fi
  "$HERE/$s.sh"
done
printf '\n\033[1;32mAll steps passed.\033[0m\n'
