# Quickstart: validating public plan pages (059)

## Prerequisites

- Toolchain from `mise.toml` (Erlang 28, Elixir 1.20, Node 24): `mise install`.
- Database: `docker compose up --wait db` (PostgreSQL 18 on localhost:5432, `pg_isready`
  healthcheck).
- `mix setup` (deps, `ecto.setup`, assets), `npm --prefix e2e ci`.
- Sign-in in dev/test uses the simulated Google provider (`/__simulated_google`); no real
  `GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET` are needed.

## Manual scenarios (dev server, `mix phx.server`)

1. **Visitor reads a team plan** (US1): in a private window open `/gallery/plans/<listed key>`.
   Expect the plan, week and exercises, `#visitor-sign-in` in the top bar, `#visitor-copy`, no
   account menu. Open an exercise; expect the back link to the plan.
2. **Visitor and a public publication** (US1): as user A publish a plan (notice
   `#publish-public-notice` visible before confirm); in a private window open
   `/gallery/publications/<id>`; expect author name, `#visitor-report`.
3. **Copy via sign-in** (US2): click `#visitor-copy`, complete the simulated sign-in as user B;
   expect to land on the same address with the copy button; nothing copied until clicked.
4. **Older publication** (US3/US4): `docker compose exec db psql -U postgres fretmonk_dev -c
   "update publications set reach='signed_in', made_public_at=null where id='<id>'"`; reload
   as visitor → `#plan-sign-in-required`, no title in HTML (`curl -s … | grep -c <title text>`
   = 0) and `x-robots-tag: noindex`. As user A open `/plan/<plan id>`: `#publication-reach`
   says signed-in only; "Make public" → confirm → visitor reads it.
5. **Withdrawal** (US4): withdraw as A (or `POST /team/publications/<id>/withdraw`); next
   visitor request `curl -i` → `404`, `x-robots-tag: noindex`, unavailable page.
6. **Rate limit** (US6): `for i in $(seq 61); do curl -s -o /dev/null -w '%{http_code}\n'
   localhost:4000/gallery/plans/<key>; done | sort | uniq -c` → 60 × `200`, 1 × `429`
   (with `retry-after`); meanwhile a request with a different `CLIENT_IP_HEADER` value (when
   configured) or from another host reads normally.

## Automated checks

| Check | Command |
|---|---|
| Reach migration, changesets, `make_public`, moderation keeps reach, export | `mix test test/fretmonk/publications_test.exs test/fretmonk/moderation_test.exs test/fretmonk/data_export_test.exs` |
| Gallery access for `nil` reader | `mix test test/fretmonk/gallery_test.exs` |
| Limiter (61st refused, other address served, recovery) and client address | `mix test test/fretmonk_web/public_plan_limiter_test.exs test/fretmonk_web/client_address_test.exs` |
| Visitor LiveView, statuses, headers, no leaks, no events | `mix test test/fretmonk_web/live/gallery_plan_visitor_live_test.exs test/fretmonk_web/live/gallery_plan_live_test.exs` |
| Publish/update notices, Make public | `mix test test/fretmonk_web/live/publish_plan_live_test.exs test/fretmonk_web/live/plan_live_test.exs` |
| Screen registry has every route | `mix test test/fretmonk_web/screen_registry_test.exs` |
| Visitor read, copy and report return | `npm --prefix e2e run test:only -- gallery-visitor` |
| Consent notices and Make public | `npm --prefix e2e run test:only -- publish-public` |
| Signed-in gallery unchanged | `npm --prefix e2e run test:only -- gallery-plan gallery-community-browse gallery-copy-flow gallery-report-flow` |
| Conformance audit and layout (visitor states) | `npm --prefix e2e run test:only -- gallery-conformance-audit design-conformance-layout` |
| Groups still balanced | `npm --prefix e2e run check:groups -- --union` |
| Final gate | `scripts/check.sh fast` |

The full browser suite is not run in a session; CI runs it when the `e2e` label is added.
