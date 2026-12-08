#!/usr/bin/env bash
# Prove a backup can be restored: backup the source, restore into a clean throwaway
# PostgreSQL, compare table by table (contracts/operations-cli.md, SC-006).
# Usage: scripts/db/verify_restore.sh [--seed-sample] [--record]
# Env: BACKUP_DATABASE (guitar_ritual_dev), RESTORE_OPERATOR (automation)
# Last line: RESTORE VERIFIED tables=<n> rows=<n>  |  RESTORE MISMATCH <table> (exit 1)
set -euo pipefail

cd "$(dirname "$0")/../.."

seed=false
record=false
for arg in "$@"; do
  case "$arg" in
    --seed-sample) seed=true ;;
    --record) record=true ;;
    *) echo "usage: $0 [--seed-sample] [--record]" >&2; exit 2 ;;
  esac
done

database="${BACKUP_DATABASE:-guitar_ritual_dev}"
operator="${RESTORE_OPERATOR:-automation}"
log="docs/operations/restore-log.md"

src=(docker compose exec -T db psql -U postgres -d "$database" -v ON_ERROR_STOP=1 -tAq)
dst=(docker compose --profile restore exec -T db_restore psql -U postgres -d "$database" -v ON_ERROR_STOP=1 -tAq)

cleanup() {
  docker compose --profile restore rm -sfv db_restore >/dev/null 2>&1 || true
}
trap cleanup EXIT

# 1. Source database, optionally with sample rows.
docker compose up -d --wait db >/dev/null
if [ "$seed" = true ]; then
  "${src[@]}" -c "INSERT INTO oban_jobs (state, queue, worker, args, scheduled_at, completed_at)
    SELECT 'completed', 'default', 'Sample.RestoreCheck', jsonb_build_object('n', n), now() at time zone 'utc', now() at time zone 'utc'
    FROM generate_series(1, 5) AS n" >/dev/null
fi

# 2. Fresh backup of the source.
backup_out="$(BACKUP_DATABASE="$database" scripts/db/backup.sh)"
echo "$backup_out"
dump="$(echo "$backup_out" | tail -n 1 | awk '{print $3}')"
bytes="$(echo "$backup_out" | tail -n 1 | awk '{print $4}')"

# 3. Clean, empty restore target (no volume).
docker compose --profile restore rm -sfv db_restore >/dev/null 2>&1 || true
docker compose --profile restore up -d --wait db_restore >/dev/null

# 4. Restore into it.
scripts/db/restore.sh "$dump" --service db_restore --database "$database"

# 5. Compare.
list_sql="SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY 1"
src_tables="$("${src[@]}" -c "$list_sql")"
dst_tables="$("${dst[@]}" -c "$list_sql")"
if [ "$src_tables" != "$dst_tables" ]; then
  echo "RESTORE MISMATCH table-list"
  exit 1
fi

fingerprint_sql=""
while read -r table; do
  [ -z "$table" ] && continue
  # oban_peers is unlogged: its rows are not part of a dump.
  [ "$table" = "oban_peers" ] && continue
  [ -n "$fingerprint_sql" ] && fingerprint_sql="$fingerprint_sql UNION ALL "
  fingerprint_sql="${fingerprint_sql}SELECT '$table', count(*), md5(coalesce(string_agg(t::text, '' ORDER BY t::text), '')) FROM public.\"$table\" t"
done <<<"$src_tables"

src_print="$("${src[@]}" -c "$fingerprint_sql ORDER BY 1")"
dst_print="$("${dst[@]}" -c "$fingerprint_sql ORDER BY 1")"

if [ "$src_print" != "$dst_print" ]; then
  mismatch="$(diff <(echo "$src_print") <(echo "$dst_print") | sed -n 's/^[<>] \([^|]*\)|.*/\1/p' | head -n 1)"
  echo "RESTORE MISMATCH ${mismatch:-unknown}"
  if [ "$record" = true ]; then
    printf '| %s | %s | %s | - | - | FAILED | %s |\n' "$(date -u +%Y-%m-%d)" "$database" "$bytes" "$operator" >>"$log"
  fi
  exit 1
fi

versions_sql="SELECT coalesce(string_agg(version::text, ',' ORDER BY version), '') FROM schema_migrations"
if [ "$("${src[@]}" -c "$versions_sql")" != "$("${dst[@]}" -c "$versions_sql")" ]; then
  echo "RESTORE MISMATCH schema_migrations"
  exit 1
fi

tables="$(echo "$src_print" | grep -c . || true)"
rows="$(echo "$src_print" | awk -F'|' '{sum += $2} END {print sum + 0}')"

# 6. Remove the throwaway database.
cleanup
trap - EXIT

# 7. Report and optionally record.
if [ "$record" = true ]; then
  printf '| %s | %s | %s | %s | %s | OK | %s |\n' \
    "$(date -u +%Y-%m-%d)" "$database" "$bytes" "$tables" "$rows" "$operator" >>"$log"
fi

echo "RESTORE VERIFIED tables=$tables rows=$rows"
