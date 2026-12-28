# Go-live runbook

Target: one application node plus a managed PostgreSQL 18, public over HTTPS (FR-001).
Variables are documented in [`production-config.md`](./production-config.md).
The production deployment on Fly.io follows [`fly-deploy.md`](./fly-deploy.md).

## 1. Prepare

- Managed PostgreSQL 18 database and user; keep `DATABASE_SSL=true`.
- Generate `SECRET_KEY_BASE` (`mix phx.gen.secret`); never commit it.
- Public host name and a DNS record for it.

## 2. Build and run the image

```bash
scripts/release/build_image.sh <tag>        # IMAGE OK fretmonk:<tag>
docker run -d --name fretmonk --restart unless-stopped -p 4000:4000 \
  -e DATABASE_URL=ecto://USER:PASS@HOST/fretmonk \
  -e SECRET_KEY_BASE=... -e PHX_HOST=app.example.com \
  fretmonk:<tag>
```

## 3. Migrate

```bash
docker run --rm -e DATABASE_URL=... -e SECRET_KEY_BASE=... -e PHX_HOST=... \
  fretmonk:<tag> /app/bin/migrate
```

## 4. TLS

Every address must be served over HTTPS only. Choose one:

- Proxy terminates TLS (load balancer, Caddy, nginx): forward to port 4000 and set
  `TRUST_FORWARDED_PROTO=true` so `X-Forwarded-Proto: https` is honoured.
- In-app TLS: mount the certificate and key and set `TLS_CERT_PATH`, `TLS_KEY_PATH`
  (and `HTTPS_PORT`).

## 5. Backups (FR-008)

Enable daily backups with at least 7 retained, then rehearse a restore, following
[`backup-restore-runbook.md`](./backup-restore-runbook.md).

## 6. Smoke checks

```bash
curl -fsS https://<host>/health                 # up
curl -sI http://<host>/ | head -n 1             # 301 to https
curl -sI https://<host>/ | grep -i strict-transport-security
```

Open `https://<host>/` in a browser: the introduction shows; `/terms`, `/privacy` open.
Load balancer probes must use HTTPS (or send `X-Forwarded-Proto: https` with
`TRUST_FORWARDED_PROTO=true`), otherwise they receive `301`.

## 7. Google sign-in

With `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` set and the redirect URI
`https://<host>/auth/google/callback` registered (see
[`production-config.md`](./production-config.md)), verify against real Google once
per browser — Chrome, Firefox and Safari:

1. Open `https://<host>/` and press the Google button; the consent popup opens.
2. Choose an account: the popup closes and the window lands on `/plan`.
3. Open the account menu and sign out; you return to `/`.
4. Open `/plan` signed out: you go to `/` and, after signing in, return to `/plan`.
5. Cancel the consent popup: the page shows the cancelled notice, no error.

Monitoring rule: alert on the log line `event=sign_in_failure_spike` (error level,
`alert=true`). It is emitted once when more than 10 counted sign-in failures occur
in 15 minutes and re-arms after a quiet 15 minutes. Also alert on
`event=google_credentials_missing` after a deploy.

## 8. Public gallery launch conditions (wave 010)

Wave 010 (the public gallery, which starts with public plan pages, spec 059) must not go live
until both items below are checked. They are operator gates: no product code, flag or text
depends on them, and the product shows no number or text for either.

- [ ] **Response time to reports.** The team has defined how quickly it answers a reported
  publication, and the number is recorded in the go-live log. Settle it before the first author
  makes a plan public.
- [ ] **Rights of team content named after commercial methods.** The rights to the team's
  exercise templates and plans named after commercial methods, books or courses are checked
  (constitution 1.9.0, Development Workflow) before the wave goes live.

## 9. Record

Fill in [`go-live-log.md`](./go-live-log.md). The product is not
live until every field there is completed.
