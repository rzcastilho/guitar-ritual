# Quickstart: validate search and sharing

**Feature**: 061-search-and-sharing | Contracts: [head-tags](./contracts/head-tags.md),
[http-routes](./contracts/http-routes.md), [ui-share](./contracts/ui-share.md) | Data:
[data-model](./data-model.md)

## Prerequisites

```bash
mise install                       # Elixir 1.20 / OTP 28, Node 24 from mise.toml
docker compose up --wait db        # PostgreSQL 18, healthy when pg_isready passes
mix setup                          # deps, ecto.setup, assets
npm --prefix e2e ci                # Playwright 1.65.2 runner
```

## Manual walkthrough (dev server)

1. `mix phx.server`, then load a bilingual team plan and a Portuguese-only one through the team API
   (`mix content.push` with two fixtures under `priv/content/`, or the `/__test__` gallery seed in the
   test env).
2. `curl -s localhost:4000/sitemap.xml` → seven fixed entries, then `/gallery/plans/<bi>`,
   `/pt-BR/gallery/plans/<bi>`, `/pt-BR/gallery/plans/<pt-only>` (contracts/http-routes.md § 2).
3. `curl -s localhost:4000/pt-BR/gallery/plans/<bi> | grep -E 'canonical|hreflang|og:|description'`
   → Portuguese title, `canonical` on itself, three alternates, facts line in Portuguese.
4. `curl -s -H 'accept-language: pt-BR' localhost:4000/gallery/plans/<bi> | grep canonical` →
   `/pt-BR/gallery/plans/<bi>`.
5. `curl -s 'localhost:4000/gallery?level=beginner&q=x' | grep canonical` → `/gallery`.
6. Sign in, publish a plan with reach "public" → it appears in the sitemap; withdraw it → it is gone,
   and `curl -si localhost:4000/gallery/publications/<id>` gives 404, `x-robots-tag: noindex` and no
   `og:` tags.
7. Open a plan page from a filtered list, press "Share" in a desktop browser → "Link copied"; paste:
   the address has no query.

## Automated checks

| Check | Command | Expected |
|---|---|---|
| Head builder (truncation, fallback, facts, URL table) | `mix test test/fretmonk_web/plan_pages_test.exs` | pass |
| Findable plans query | `mix test test/fretmonk/gallery_findable_test.exs` | pass |
| Site map content and freshness | `mix test test/fretmonk_web/controllers/crawler_controller_test.exs` | pass |
| Plan page heads, refused states, identity independence, `/pt-BR` routes | `mix test test/fretmonk_web/live/gallery_plan_seo_test.exs` | pass |
| Gallery list head | `mix test test/fretmonk_web/live/gallery_list_seo_test.exs` | pass |
| Existing spec 055 / 059 / 060 behavior | `mix test test/fretmonk_web/seo_head_test.exs test/fretmonk_web/public_pages_seo_test.exs test/fretmonk_web/plugs/public_plan_gate_test.exs test/fretmonk_web/live/gallery_visitor_live_test.exs` | pass (the `/gallery` "no tags" assertion of spec 055 updated per head-tags.md § 3) |
| Screen registry covers the new routes | `mix test test/fretmonk_web/screen_registry_test.exs` | pass |
| Spec placement in browser groups | `npm --prefix e2e run check:groups` | pass |
| Share action (copy, share menu stub, abort, denied clipboard, keyboard, 44 pt) | `npm --prefix e2e run test:only -- gallery-share` | pass |
| `/pt-BR` plan address for signed-in and visitor, prefixed links | `npm --prefix e2e run test:only -- gallery-seo` | pass |
| Existing visitor plan reading | `npm --prefix e2e run test:only -- gallery-visitor-read` | pass |
| Landing SEO unaffected | `npm --prefix e2e run test:only -- landing-seo` | pass |
| Conformance audit (plan page both themes, 1440 and 320, new route) | `npm --prefix e2e run test:only -- gallery-conformance-audit` | pass |
| Final gate | `scripts/check.sh fast` | pass |

The full browser suite is not run in a session; CI runs it when the `e2e` label is added.

## Pre-merge manual verification (operator)

- Paste a production plan URL (bilingual team plan, Portuguese address, and a public community plan)
  into a chat app and a social network preview debugger; record title, facts line and image in
  `docs/operations/` with the wave 010 audit.
- Press "Share" on a phone with a native share menu (iOS Safari, Android Chrome); confirm the menu
  shows the plan title and preferred address, and that closing it shows nothing; record results in
  the PR description.
- Compare the Published plan screen with `published-plan.png` at 1440 points and check it at 320
  points (constitution VIII); record results in the PR description.
