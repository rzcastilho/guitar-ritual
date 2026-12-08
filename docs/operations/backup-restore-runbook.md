# Backup and restore runbook

Requirement: a daily backup of the whole database, at least the last 7 kept, and a
restore that has been rehearsed (FR-008, SC-006).

## What is backed up

`pg_dump --format=custom` of the whole database, one file per run:
`backups/<database>-<YYYYMMDDTHHMMSSZ>.dump` (the directory is git-ignored). After each
run only the newest `BACKUP_RETAIN` files (default and minimum `7`) remain.

## Daily backups in production

Pick one mechanism and record it in `go-live-log.md`:

1. **Managed database backups** (preferred): enable the provider's automated daily
   backups with at least 7 days of retention and point-in-time recovery if offered.
2. **Scheduled `backup.sh` in URL mode** on any host with Docker:

   ```bash
   BACKUP_DATABASE_URL='postgres://USER:PASS@HOST:5432/guitar_ritual' \
   BACKUP_DIR=/var/backups/guitar-ritual BACKUP_RETAIN=7 \
   scripts/db/backup.sh
   ```

   systemd timer (`/etc/systemd/system/guitar-ritual-backup.service` and `.timer`):

   ```ini
   [Service]
   Type=oneshot
   WorkingDirectory=/opt/guitar-ritual
   EnvironmentFile=/etc/guitar-ritual/backup.env
   ExecStart=/opt/guitar-ritual/scripts/db/backup.sh

   [Timer]
   OnCalendar=*-*-* 03:00:00 UTC
   Persistent=true

   [Install]
   WantedBy=timers.target
   ```

   or cron: `0 3 * * * cd /opt/guitar-ritual && . /etc/guitar-ritual/backup.env && scripts/db/backup.sh`.

   `backup.sh` exits non-zero on failure and prints `BACKUP OK <path> <bytes>` on success;
   alert on a non-zero exit. Copy the dumps off the host.

## Local backup

```bash
docker compose up -d --wait db
scripts/db/backup.sh            # BACKUP_DATABASE defaults to guitar_ritual_dev
```

## Restore

Restore always targets an **empty** database; the script refuses otherwise.

```bash
docker compose --profile restore up -d --wait db_restore
scripts/db/restore.sh backups/<file>.dump --service db_restore --database guitar_ritual_dev
```

For a managed database, create an empty database and run
`docker run --rm -i postgres:18 pg_restore --no-owner --exit-on-error -d "$TARGET_URL" < backups/<file>.dump`.
Afterwards run `bin/migrate` of the release (it is a no-op when the schema is current)
and check `/health`.

## Verify that restoring works

```bash
scripts/db/verify_restore.sh --seed-sample --record
```

It backs up the source, restores into a clean throwaway PostgreSQL, compares the table
list, per-table row counts and content checksums (unlogged `oban_peers` is skipped) and
the `schema_migrations` versions, removes the throwaway database and prints
`RESTORE VERIFIED tables=<n> rows=<n>`. `--record` appends a row to
[`restore-log.md`](./restore-log.md). Repeat after every schema change and at least
quarterly.
