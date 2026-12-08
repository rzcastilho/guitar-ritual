#!/usr/bin/env bash
# Shell test: backup.sh keeps exactly 7 files after eight runs and rejects BACKUP_RETAIN=3.
set -euo pipefail

cd "$(dirname "$0")/../.."

docker compose up -d --wait db >/dev/null

dir="$(mktemp -d -p "$PWD" .retention-test.XXXXXX)"
trap 'rm -rf "$dir"' EXIT
relative="$(basename "$dir")"

export BACKUP_DATABASE="${BACKUP_DATABASE:-postgres}"
export BACKUP_DIR="$relative"

for _ in 1 2 3 4 5 6 7 8; do
  scripts/db/backup.sh >/dev/null
done

count="$(ls -1 "$dir"/*.dump | wc -l | tr -d ' ')"
if [ "$count" != "7" ]; then
  echo "FAIL: expected 7 backups after 8 runs, found $count" >&2
  exit 1
fi

if BACKUP_RETAIN=3 scripts/db/backup.sh >/dev/null 2>&1; then
  echo "FAIL: BACKUP_RETAIN=3 was accepted" >&2
  exit 1
fi

echo "PASS: retention keeps 7, rejects BACKUP_RETAIN=3"
