# Quickstart: Browse the gallery without an account (060)

Validation guide. Contracts: [http-routes](./contracts/http-routes.md), [contexts](./contracts/contexts.md),
[ui](./contracts/ui.md). Data rules: [data-model](./data-model.md).

## Prerequisites

```bash
mise install                      # Elixir 1.20 / OTP 28, Node 24 (mise.toml)
docker compose up --wait db       # PostgreSQL 18 on localhost:5432 (pg_isready healthcheck)
mix setup                         # deps, DB, seeds (team plans)
npm --prefix e2e ci               # Playwright 1.65.2
```

No Google credentials needed: sign-in uses the local fake provider (`/__simulated_google`) in dev/test.

## Run

```bash
mix phx.server                    # http://localhost:4000
```

## Manual scenarios

1. **Visitor list (US1)** — private window, open `/gallery`: list, filters, count and cards render;
   no redirect to `/sign-in`. Choose level "beginner" and topic "chords": the address becomes
   `/gallery?level=beginner&topic=chords`; every card matches; Back returns to the previous filters.
   Open the same address in another private window: same cards and count.
2. **Reach (US2)** — signed in as an author, publish a plan "signed-in users only" with a unique word in
   its description. As visitor, search that word: "nothing found" + clear filters; the count excludes
   it. Signed in, same address: it is listed and counted. Make it public on `/plan/:id`: the visitor's
   next load lists it. Withdraw it: gone on the next load for everyone.
3. **Empty** — with no listed team plan and only signed-in-only publications (test DB), a visitor sees
   the empty state with no count and no clear action; a signed-in user sees the list.
4. **Landing (US3)** — open `/` and `/pt-BR` signed out: three team cards in the page's language, each
   opening `/gallery/plans/<key>` with no sign-in; `#landing-plans-cta` opens `/gallery`. Unlist a team
   plan (team API): the next landing load no longer shows it.
5. **Header (US4)** — visitor on `/gallery?level=beginner`: `#visitor-sign-in` and `#visitor-start-free`
   point to `/sign-in?return_to=%2Fgallery%3Flevel%3Dbeginner`; finish the fake sign-in: back on the
   filtered list with today's navigation. `/sign-in?return_to=https://example.com` never leaves the product.
6. **Language (US5)** — `curl -H 'accept-language: pt-BR' localhost:4000/gallery` vs `en-US`: interface
   and team titles differ by language; community titles identical.
7. **Limit (US6)** — `for i in $(seq 61); do curl -s -o /dev/null -w '%{http_code}\n' localhost:4000/gallery; done | sort | uniq -c`
   → 60 × `200`, 1 × `429` with `retry-after`. Plan pages are still `200` from the same address
   (separate bucket). After 60 s, `200` again. Filter changes in an open page are never refused.

## Automated checks (targeted, never the full suite)

```bash
mix test test/fretmonk/gallery_test.exs \
         test/fretmonk_web/live/gallery_live_test.exs \
         test/fretmonk_web/live/gallery_visitor_live_test.exs \
         test/fretmonk_web/public_plan_limiter_test.exs \
         test/fretmonk_web/plugs/gallery_list_gate_test.exs \
         test/fretmonk_web/plugs/public_plan_gate_test.exs \
         test/fretmonk_web/landing_test.exs \
         test/fretmonk_web/controllers/page_controller_test.exs \
         test/fretmonk_web/screen_registry_test.exs

npm --prefix e2e run test:only -- gallery-visitor-list
npm --prefix e2e run test:only -- gallery-visitor-read gallery-visitor-return
npm --prefix e2e run test:only -- gallery-browse gallery-search gallery-entry
npm --prefix e2e run test:only -- landing
npm --prefix e2e run test:only -- gallery-conformance-audit gallery-a11y
npm --prefix e2e run check:groups

scripts/check.sh fast             # final gate (format, credo, compile warnings, unit tests, group check)
```

Expected: all green. `gallery_live_test.exs` "redirects a signed-out visitor" is replaced by the
visitor assertions; `landing_test.exs` and `e2e/tests/landing.spec.ts` assert `#landing-plans-cta`
→ `/gallery` instead of `/sign-in`.
