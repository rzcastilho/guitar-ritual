#!/usr/bin/env bash
# Whole-database backup in pg_dump custom format (contracts/operations-cli.md).
# Env: BACKUP_DATABASE (guitar_ritual_dev), BACKUP_DATABASE_URL (URL mode),
#      BACKUP_DIR (backups), BACKUP_RETAIN (7, values < 7 are rejected).
# Last line: BACKUP OK <path> <bytes>
set -euo pipefail

cd "$(dirname "$0")/../.."

database="${BACKUP_DATABASE:-guitar_ritual_dev}"
dir="${BACKUP_DIR:-backups}"
retain="${BACKUP_RETAIN:-7}"

case "$retain" in
  '' | *[!0-9]*)
    echo "BACKUP_RETAIN must be a number, got '$retain'" >&2
    exit 2
    ;;
esac
if [ "$retain" -lt 7 ]; then
  echo "BACKUP_RETAIN must be at least 7, got $retain" >&2
  exit 2
fi

mkdir -p "$dir"

if [ -n "${BACKUP_DATABASE_URL:-}" ]; then
  # URL mode: the name in the file comes from the URL path (no credentials).
  database="$(printf '%s' "$BACKUP_DATABASE_URL" | sed -e 's/[?#].*$//' -e 's|^.*/||')"
fi

# Unique even for several runs within one second.
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
path="$dir/$database-$stamp.dump"
n=1
while [ -e "$path" ]; do
  path="$dir/$database-${stamp%Z}$(printf '%02d' "$n")Z.dump"
  n=$((n + 1))
done

tmp="$path.partial"
trap 'rm -f "$tmp"' EXIT

if [ -n "${BACKUP_DATABASE_URL:-}" ]; then
  docker run --rm postgres:18 pg_dump --format=custom "$BACKUP_DATABASE_URL" >"$tmp"
else
  docker compose exec -T db pg_dump --format=custom -U postgres -d "$database" >"$tmp"
fi

mv "$tmp" "$path"
trap - EXIT

# Prune: keep the newest $retain dumps of this database (by modification time).
# shellcheck disable=SC2012
ls -1t "$dir/$database"-*.dump 2>/dev/null | tail -n +"$((retain + 1))" | while read -r old; do
  rm -f "$old"
done

bytes="$(wc -c <"$path" | tr -d ' ')"
echo "BACKUP OK $path $bytes"
