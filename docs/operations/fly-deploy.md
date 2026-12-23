# Fly.io deployment

Fretmonk runs on Fly.io as two apps in region `gru` (São Paulo):

| App | What | Mode |
|---|---|---|
| `fretmonk` | Phoenix release built from `Dockerfile` | Scales to zero when idle (`auto_stop_machines = 'stop'`) |
| `fretmonk-db` | Self-managed Fly Postgres (flex), 3 GB volume | Always on |

The app and database **must** stay in the same region. Variables are documented in
[`production-config.md`](./production-config.md); the non-secret ones are fixed in
`fly.toml`.

## Settings specific to Fly

- `TRUST_FORWARDED_PROTO=true`: Fly's proxy terminates TLS and always sets
  `X-Forwarded-Proto`, and the machine is not reachable directly from the internet.
- `DATABASE_SSL=false`: Fly Postgres flex over `.flycast` has no TLS. Traffic stays on
  Fly's private WireGuard network.
- `ECTO_IPV6=true` and `rel/env.sh.eex`: Fly's private network is IPv6 only.
- The `/health` check sends `X-Forwarded-Proto: https`, so `ForceSSL` does not answer it with a `301`.
- `release_command = '/app/bin/migrate'` runs migrations in a temporary machine before
  any production machine changes. A failed migration stops the deploy.
- Scale-to-zero means the Oban prune crons (03:00–03:45 UTC) run only when the machine
  happens to be awake. This was accepted: they are housekeeping only. For reliable crons and no cold
  starts, set `min_machines_running = 1` (about $3/month more).

## Custom domains

`fretmonk.app` is the canonical host (`PHX_HOST`). `fretmonk.com`, `www.fretmonk.com`,
`www.fretmonk.app` and `fretmonk.fly.dev` redirect to it (`CANONICAL_HOST_REDIRECT=true`,
`FretmonkWeb.Plugs.CanonicalHost`). The app works on one host only: the LiveView socket
accepts that origin alone and Google sign-in returns to it.

Each hostname has a Fly certificate (`fly certs list --app fretmonk`). DNS (GoDaddy) for
each of the four hostnames:

| Type | Value |
|---|---|
| `A` | `66.241.124.177` (shared IPv4 of the app) |
| `AAAA` | `2a09:8280:1::24c:8dc0:0` (dedicated IPv6 of the app) |

`www` hosts may stay a `CNAME` to their apex instead. Check issuance with
`fly certs check <host> --app fretmonk`. The Google OAuth client must list
`https://fretmonk.app/auth/google/callback`.

## First-time setup

Prerequisites: `flyctl` authenticated (`fly auth login`), a clean committed tree,
Google OAuth credentials (optional), Cloudflare R2 bucket for backups.

```bash
# 1. App (not `fly launch`: it would overwrite fly.toml)
fly apps create fretmonk --org personal

# 2. Database. Save the printed superuser password: it is shown once.
fly postgres create --name fretmonk-db --region gru \
  --initial-cluster-size 1 --vm-size shared-cpu-1x \
  --vm-memory 512 --volume-size 3 --flex
fly status --app fretmonk-db            # must stay running, never auto-stopped
fly postgres connect -a fretmonk-db     # SHOW server_version;  → PG_MAJOR below

# 3. Attach: sets the DATABASE_URL secret on fretmonk
fly postgres attach fretmonk-db --app fretmonk --database-name fretmonk

# 4. Secrets
fly secrets set --app fretmonk SECRET_KEY_BASE="$(mix phx.gen.secret)"
fly secrets set --app fretmonk GOOGLE_CLIENT_ID=... GOOGLE_CLIENT_SECRET=...   # optional

# 5. Deploy
fly deploy --app fretmonk
```

Register `https://fretmonk.app/auth/google/callback` as an authorized redirect URI
on the Google OAuth client.

### Smoke checks

```bash
curl -fsS https://fretmonk.app/health                           # up
curl -sI http://fretmonk.app/ | head -n 1                       # 301 to https
curl -sI https://fretmonk.app/ | grep -i strict-transport   # HSTS
fly checks list --app fretmonk                                  # passing
```

After the idle window, `fly status --app fretmonk` shows the machine stopped. The next
request wakes it.

## GitHub Actions operations

Workflows in `.github/workflows/`. Each one fails, which sends GitHub's failure email, when its
check does not pass.

| Workflow | Schedule | What |
|---|---|---|
| `backup.yml` | daily 04:37 UTC | `flyctl proxy` to `fretmonk-db`, `pg_dump` custom format, verify, upload to `s3://$R2_BUCKET/fretmonk/<stamp>.dump` + `.sha256` |
| `backup-freshness.yml` | daily 15:03 UTC | Fails when the newest backup is older than 36 h |
| `uptime-check.yml` | every 2 h | `GET https://fretmonk.app/health`, two attempts 60 s apart (cold-start grace) |
| `capacity-check.yml` | every 2 h | Disk and memory of `fretmonk-db` through Fly Prometheus |
| `tests.yml` | pull requests, pushes to `main`, daily 06:17 UTC, manual | Stages of `scripts/check.sh`: `fast` on every run, `browser` (Playwright) on every run except pull requests without the `e2e` label |
| `restore-rehearsal.yml` | manual | Restores a dump into a throwaway Postgres and checks integrity |

Repository secrets and variables:

| Name | Kind | Value |
|---|---|---|
| `FLY_API_TOKEN` | secret | Org-scoped token (`fly tokens create org personal`), needed for `flyctl proxy` and the Prometheus API |
| `PG_PASSWORD` | secret | Superuser password of `fretmonk-db` |
| `R2_ACCOUNT_ID`, `R2_BUCKET` | secret | Cloudflare R2 account and bucket |
| `R2_BACKUP_ACCESS_KEY_ID`, `R2_BACKUP_SECRET_ACCESS_KEY` | secret | R2 key with write access |
| `R2_READ_ACCESS_KEY_ID`, `R2_READ_SECRET_ACCESS_KEY` | secret | R2 key with read access |
| `PG_MAJOR` | variable | Postgres major of `fretmonk-db` (e.g. `17`) |

Rehearse a restore after the first backup:
`gh workflow run restore-rehearsal.yml` (blank key = newest).

Run the browser suite on a branch before merging: `gh workflow run tests.yml --ref <branch>`. The
run has one job per group of `e2e/groups.json` (`Browser group: <name>`), and a failed group never
stops another. The run's page lists, per Playwright project, what passed, failed and was flaky.

## Routine operations

```bash
fly deploy --app fretmonk                    # upgrade (migrations run first)
fly logs --app fretmonk                      # app logs; same for fretmonk-db
fly status --app fretmonk                    # stopped when idle is expected
fly secrets set --app fretmonk KEY=value     # triggers a redeploy
fly postgres connect -a fretmonk-db          # one-off inspection
fly ssh console --app fretmonk -C "/app/bin/fretmonk remote"   # IEx on the running node
fly volumes list --app fretmonk-db && fly volumes extend <VOLUME_ID> --size 5
```

Team identities (see `Fretmonk.Release`):

```bash
fly ssh console --app fretmonk -C '/app/bin/fretmonk eval "Fretmonk.Release.grant_team_identity(\"label\")"'
```
