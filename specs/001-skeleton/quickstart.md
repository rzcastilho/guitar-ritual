# Quickstart: validate the navigable skeleton (001-skeleton)

Runnable validation guide. Contracts: [http-routes](./contracts/http-routes.md), [ui-screens](./contracts/ui-screens.md), [observability](./contracts/observability.md), [client-catalog](./contracts/client-catalog.md), [operations-cli](./contracts/operations-cli.md). Data: [data-model.md](./data-model.md).

## Prerequisites

- `mise` (installs Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 from `mise.toml`): `mise install`
- Docker with Compose v2 (PostgreSQL 18 runs only in the `db` service)
- Playwright 1.65.2 browsers (present in the agent image; locally `npx --prefix e2e playwright install chromium`)

## 1. Set up and run in development

```sh
docker compose up -d --wait db           # returns once pg_isready passes
mise exec -- mix setup                   # deps.get, ecto.setup, assets.setup, npm ci (assets, e2e)
mise exec -- mix phx.server              # http://localhost:4000
```

Expected: `http://localhost:4000/` shows the sign-in screen in Portuguese with the introduction, terms link and privacy link and **no** sign-in button. `/plan`, `/practice`, `/exercises` show the frame with three menu items; the current one is bold + underlined and has `aria-current="page"`. `/nope` shows the not-found screen with status 404. (HTTPS redirect is disabled in dev; it is validated in step 3.)

## 2. Unit, integration and client tests

```sh
mise exec -- mix test                    # ExUnit: routes, ForceSSL, health, catalog coverage, error log, frame LiveViews
npm --prefix assets run typecheck        # tsc --noEmit
npm --prefix assets test                 # Vitest: catalog t/tn + key parity, offline indicator, service worker handler
```

Expected: all green. Key assertions: health `up`/200 and `down`/503 (slow stub answered in < 5 s); plain-HTTP request → 301 to `https://…same path` with prod options; HSTS header present; captured blocking-error log contains `request_id route action error_kind params` and none of the sent cookie, `x-forwarded-for` IP, `email` or `name` values; every rendered text/accessible name is a catalog key under the fallback locale.

## 3. Browser acceptance against a production-mode build

```sh
npm --prefix e2e test                    # Playwright starts scripts/e2e/start_prod.sh (https://localhost:4443, http://localhost:4080)
```

Covers, per screen: US1 content and links; HTTP→HTTPS 301 + HSTS; US2 navigation/highlight; US3 keyboard traversal with visible focus; axe WCAG 2.1 AA; targets ≥ 44×44; widths 320/768/1920 without horizontal scroll/overlap/clipping, also with +40 % text; reduced motion; US4 offline notice after one visit (`context.setOffline(true)` + reload) and offline indicator appearing/disappearing; 404 screen; SC-009 load timing (< 2000 ms) written to `e2e/results/performance.json`.

Record the timing result in `docs/operations/performance-log.md`.

## 4. Health check, including database down (SC-005)

```sh
curl -ksS https://localhost:4443/health                 # → up   (200)
docker compose stop db
time curl -ksS -o /dev/null -w '%{http_code}\n' https://localhost:4443/health   # → 503 in < 5 s
docker compose start db && docker compose up -d --wait db
curl -ksS https://localhost:4443/health                 # → up again
curl -sS -o /dev/null -w '%{http_code} %{redirect_url}\n' http://localhost:4080/health   # → 301 https://localhost/health
```

## 5. Backup and tested restore (FR-008, SC-006)

```sh
scripts/db/backup.sh                                # BACKUP OK backups/guitar_ritual_dev-<ts>.dump <bytes>
scripts/db/verify_restore.sh --seed-sample --record # RESTORE VERIFIED tables=<n> rows=<n>
```

Expected: a new row with today's date and outcome `OK` in `docs/operations/restore-log.md`; `db_restore` container removed afterwards; running `backup.sh` eight times leaves exactly 7 files in `backups/`.

## 6. Production image (FR-001)

```sh
scripts/release/build_image.sh                      # IMAGE OK guitar-ritual:<sha>
docker run --rm --network host \
  -e DATABASE_URL=ecto://postgres:postgres@localhost/guitar_ritual_e2e -e DATABASE_SSL=false \
  -e SECRET_KEY_BASE="$(mise exec -- mix phx.gen.secret)" -e PHX_HOST=localhost -e PORT=4100 \
  -e TRUST_FORWARDED_PROTO=true guitar-ritual:<sha>
curl -sS -H 'X-Forwarded-Proto: https' http://localhost:4100/health   # → up
curl -sS -o /dev/null -w '%{http_code}\n' http://localhost:4100/       # → 301
```

## 7. Full pre-merge gate

```sh
scripts/check.sh
```

## 8. Go-live (manual, outside this feature)

The first public deploy does not gate the PR. When it is done, follow `docs/operations/go-live-runbook.md` and fill `docs/operations/go-live-log.md`.

## Adding a language

All interface text comes from the catalog; adding a language adds files, not screens or templates.

1. Server: add `priv/gettext/<lang>/LC_MESSAGES/default.po` and `errors.po` (copy `pt_BR`, translate every `msgstr`, keep the `Plural-Forms` header of the language) and list the locale in `locales:` of `GuitarRitualWeb.Gettext`.
2. Client: add `assets/js/i18n/locales/<lang>.json` with the same keys and plural shapes (`one`/`other`) as `pt-BR.json`, and register it in `LOCALES` of `assets/js/i18n/catalog.ts`.
3. Run `mix test` and `npm --prefix assets test`: they fail on any missing translation or any key/plural-shape difference between locale files.
