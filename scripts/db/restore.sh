#!/usr/bin/env bash
# Restore a custom-format dump into an EMPTY database (contracts/operations-cli.md).
# Usage: scripts/db/restore.sh <dump-file> [--service db_restore] [--database <name>]
# Last line: RESTORE OK <database>
set -euo pipefail

cd "$(dirname "$0")/../.."

dump=""
service="db_restore"
database="guitar_ritual_dev"

while [ $# -gt 0 ]; do
  case "$1" in
    --service) service="${2:?--service needs a value}"; shift 2 ;;
    --database) database="${2:?--database needs a value}"; shift 2 ;;
    -*) echo "unknown option $1" >&2; exit 2 ;;
    *) dump="$1"; shift ;;
  esac
done

if [ -z "$dump" ] || [ ! -f "$dump" ]; then
  echo "usage: $0 <dump-file> [--service db_restore] [--database <name>]" >&2
  exit 2
fi

if [ "$service" = "db_restore" ]; then
  compose=(docker compose --profile restore exec -T "$service")
else
  compose=(docker compose exec -T "$service")
fi

psql_q() { "${compose[@]}" psql -U postgres -d "$1" -v ON_ERROR_STOP=1 -tAc "$2"; }

exists="$(psql_q postgres "SELECT 1 FROM pg_database WHERE datname = '$database'")"
if [ "$exists" = "1" ]; then
  tables="$(psql_q "$database" "SELECT count(*) FROM pg_tables WHERE schemaname NOT IN ('pg_catalog', 'information_schema')")"
  if [ "$tables" != "0" ]; then
    echo "refusing to restore: database $database already has $tables tables" >&2
    exit 1
  fi
else
  psql_q postgres "CREATE DATABASE \"$database\"" >/dev/null
fi

"${compose[@]}" pg_restore -U postgres -d "$database" --no-owner --exit-on-error <"$dump"

echo "RESTORE OK $database"
