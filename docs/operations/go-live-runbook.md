# Go-live runbook

Target: one application node plus a managed PostgreSQL 18, public over HTTPS (FR-001).
Variables are documented in [`production-config.md`](./production-config.md).

## 1. Prepare

- Managed PostgreSQL 18 database and user; keep `DATABASE_SSL=true`.
- Generate `SECRET_KEY_BASE` (`mix phx.gen.secret`); never commit it.
- Public host name and a DNS record for it.

## 2. Build and run the image

```bash
scripts/release/build_image.sh <tag>        # IMAGE OK guitar-ritual:<tag>
docker run -d --name guitar-ritual --restart unless-stopped -p 4000:4000 \
  -e DATABASE_URL=ecto://USER:PASS@HOST/guitar_ritual \
  -e SECRET_KEY_BASE=... -e PHX_HOST=app.example.com \
  guitar-ritual:<tag>
```

## 3. Migrate

```bash
docker run --rm -e DATABASE_URL=... -e SECRET_KEY_BASE=... -e PHX_HOST=... \
  guitar-ritual:<tag> /app/bin/migrate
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

## 7. Record

Fill in [`go-live-log.md`](./go-live-log.md). The product is not
live until every field there is completed.
