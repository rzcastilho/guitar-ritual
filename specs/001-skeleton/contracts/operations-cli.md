# Contract: Operations commands (FR-001, FR-008, SC-009)

Scripts are POSIX `sh`/`bash`, run from the repository root, exit `0` on success and non-zero on any failure, print a final one-line status. All PostgreSQL client tools run inside containers (`docker compose exec -T db …` or `docker run --rm postgres:18 …`).

## `scripts/db/backup.sh`

| Input | Default | Meaning |
|---|---|---|
| `BACKUP_DATABASE` | `guitar_ritual_dev` | database name (local mode, compose service `db`) |
| `BACKUP_DATABASE_URL` | unset | if set: URL mode (production scheduled dump), uses `docker run --rm postgres:18 pg_dump` |
| `BACKUP_DIR` | `backups` | output directory (git-ignored) |
| `BACKUP_RETAIN` | `7` | backups kept after pruning; values < 7 are rejected |

Output: `backups/<db>-<YYYYMMDDTHHMMSSZ>.dump` (custom format); stdout last line `BACKUP OK <path> <bytes>`.

## `scripts/db/restore.sh <dump-file> [--service db_restore] [--database <name>]`

Restores into an **empty** database (creates it; refuses if it already has tables). `pg_restore --no-owner --exit-on-error`. Last line `RESTORE OK <database>`.

## `scripts/db/verify_restore.sh [--seed-sample] [--record]`

1. `docker compose up -d --wait db`; optional sample `oban_jobs` rows in the source.
2. Fresh backup of the source (via `backup.sh`).
3. `docker compose --profile restore up -d --wait db_restore` (no volume → clean, empty).
4. `restore.sh` into `db_restore`.
5. Compare source vs. restored: table list; per-table `count(*)`; per-table `md5(string_agg(t::text, '' ORDER BY t::text))` (unlogged `oban_peers` skipped); `schema_migrations` versions.
6. `docker compose --profile restore rm -sfv db_restore`.
7. Last line `RESTORE VERIFIED tables=<n> rows=<n>` or `RESTORE MISMATCH <table>` (exit 1). With `--record`, appends the result row to `docs/operations/restore-log.md`.

## `scripts/release/build_image.sh [tag]`

Reads Erlang/Elixir versions from `mise.toml`, builds the `Dockerfile` with matching build args, tags `guitar-ritual:<tag|git short sha>`. Last line `IMAGE OK guitar-ritual:<tag>`.

Image runtime contract: `docker run -e DATABASE_URL=… -e SECRET_KEY_BASE=… -e PHX_HOST=… -p 4000:4000 guitar-ritual:<tag>` starts the app in production mode; `docker run … guitar-ritual:<tag> /app/bin/migrate` runs migrations. Variables documented in `docs/operations/production-config.md`.

## `scripts/e2e/start_prod.sh`

Builds a `MIX_ENV=prod` release with digested assets, ensures database `guitar_ritual_e2e` exists and is migrated in compose `db`, generates a self-signed certificate (into `tmp/e2e-cert/`, git-ignored), and starts the release with HTTPS on `4443` and the redirecting HTTP listener on `4080`. Used by Playwright's `webServer`; ready when `https://localhost:4443/health` returns `up`.

## `scripts/check.sh`

Runs every pre-merge automated check in order (format, compile with warnings as errors, gettext up-to-date, `mix test`, TypeScript typecheck, Vitest, Playwright). Exit code is the first failure's.
