# Implementation Plan: Browse the gallery without an account

**Branch**: `060-public-gallery-list` (git: `feature/060-public-gallery-list`) | **Date**: 2026-12-28 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/060-public-gallery-list/spec.md` (breakdown feature 002, public-gallery-list; wave 010).

## Summary

Open the existing gallery list (`/gallery`, `FretmonkWeb.GalleryLive`) to visitors with no session,
at the same address and with the same filters, and show the team's newest plans on the landing page.
A visitor's list, count, search and empty-state decision are computed over one reader-visible set:
listed team plans plus `:published` publications whose `reach` is `:public` (spec 059). Signed-in
users keep today's list.

Technical approach (research):

- `/gallery` moves from the `:frame` live session to its own `:gallery_list` session with
  `{UserAuth, :mount_current_scope}` and `visitor_session/1` (R-01), so the scope is optional and
  every entry from another session is a full page load.
- `Fretmonk.Gallery.list_plans/count_plans/any_plans?` accept `reader = nil | %Scope{}` plus a content
  language; for `nil` the community side adds `reach == :public` (R-02, R-03). No migration.
- A `GalleryListGate` plug counts each HTTP opening of `/gallery` in a new `:gallery_list` bucket of
  the existing `PublicPlanLimiter` (60/min per address, separate from plan pages) and answers the
  spec 059 429 page when over (R-04). LiveView patches are not counted.
- `Layouts.visitor` gains "Start free" next to "Sign in"; `GalleryLive` renders it for `nil` with a
  sign-in `return_to` built from normalized filters (R-06, R-07).
- Landing `#plans` section: CTA to `/gallery` with new label, up to three `plan_card`s from
  `Gallery.landing_plans/2`, queried per request (R-05, R-09).

Assumptions recorded (no human available in this headless run): (1) level/topic/source changes now
add a browser history entry, for signed-in users too (R-08; rejected: keep `replace: true`, which
fails US1-8); (2) the 60/min list limit reuses the single limiter config row, applied per bucket
(rejected: a second config row, which would make "one place" two); (3) the landing selection is not
cached (rejected: 60 s cache — no need, and "within one minute" is met with zero delay).

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28 (pinned in `mise.toml`); TypeScript on Node 24 (`mise.toml`) for assets and Playwright

**Primary Dependencies**: Phoenix 1.8, Phoenix LiveView 1.1, Ecto SQL / Postgrex, Gettext, Oban (unchanged, not used by this feature); no new dependency

**Storage**: PostgreSQL 18 (Docker Compose service `db`, localhost:5432, `pg_isready` healthcheck so `docker compose up --wait` returns when ready; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`); no migration — reads `gallery_plans`, `gallery_plan_texts`, `publications`, `users.name`; limiter hits in the existing in-memory ETS table only

**Testing**: ExUnit + `Phoenix.LiveViewTest` + LazyHTML (context, limiter, plug, LiveViews, landing controller); Playwright 1.65.2 (`@playwright/test` pinned to the image) via `npm --prefix e2e run test:only -- <spec>`; `scripts/check.sh fast` as final gate

**Target Platform**: one Phoenix node (Fly.io) + PostgreSQL; modern desktop and mobile browsers, 320–1920 points

**Project Type**: web application (Phoenix monolith, LiveView + TypeScript hooks)

**Performance Goals**: a visitor list load = the same two queries as today (page of 20 + count) plus `any_plans?` only when the count is 0, and one ETS operation; landing adds one `LIMIT 3` query + one localization query; constitution scale 1,000 users / 100 concurrent

**Constraints**: no new address; 60 openings / 60 s / address for the list, separate from plan pages, configurable in one place; changes visible on the next request (no cache, `no-store`); no visitor record beyond the 60 s window; no SEO/preview additions (feature 003); signed-in list unchanged except history entries (R-08)

**Scale/Scope**: 1 route moved to a new live session, 1 context module extended (4 functions), 1 GenServer generalized (bucket), 1 new plug, 1 layout changed, 1 LiveView changed, landing controller + template, 1 catalog string changed (PT+EN), design docs rows, ~6 ExUnit files touched, 1 new + ~4 updated Playwright specs

Google sign-in is not changed: the popup OpenID Connect authorization-code flow (scopes `openid email
profile`, callback `/auth/google/callback`, `GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET` read at runtime
and documented in `docs/operations/production-config.md`, configurable provider endpoints, local fake
provider in dev/test/e2e that production never trusts by default) is reused as is. This feature only
hands it a sanitized `return_to` (`/gallery?<filters>`).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.* Constitution 1.9.0.

- [x] **I. Practice never stalls** — N/A for behavior: no practice session, timer, metronome or offline queue is touched; the list is read-only and its failure state says what happened and offers retry, with no codes. Service worker unchanged.
- [x] **II. Durable data on the server** — all data stays in PostgreSQL; the feature adds no write path; every existing write keeps requiring `%Scope{}`; `nil` reaches only read functions (contracts/contexts.md).
- [x] **III. Timing and audio accuracy** — N/A: no timing or audio code changes.
- [x] **IV. Privacy and untrusted content** — one reader-visible set R(nil) = listed team plans + `published`+`public` publications for cards, count, search and empty state, so `signed_in` publications can not leak (data-model § 2); cards show only display name, never email/id/copies/reports; no account, visitor id or feature-use event; limiter keeps only address + timestamp in memory for 60 s; filters never logged; author text escaped plain text.
- [x] **V. Accessible and bilingual** — the one changed string has PT+EN catalog entries; visitor language from `accept-language` (spec 059 R-09), team text all-or-nothing fallback; existing accessible components, one `h1`, live count; axe AA and 320/1440 layout checks for visitor `/gallery` and landing.
- [x] **VI. Agnostic specs, simplest solution** — technical choices only in this plan; no table, no column, no dependency; limiter gains a bucket key instead of a second process. Deviation (new live session) justified in Complexity Tracking.
- [x] **VII. Autonomous development** — plan, data model and contracts concrete enough for `tasks`/`analyze`; the two wave-010 operator gates stay operator-only (no tasks).
- [x] **VIII. Design system conformance** — screens touched listed below; gallery visitor state reuses `Layouts.visitor`, filters and `plan_card`; landing cards reuse `plan_card` (the design already shows three cards); only `--fm-*` tokens; registry rows in `docs/system-design/06-screens.md` and the runtime conformance audit updated in the same change.
- [x] **IX. Free practice, fair Pro** — browsing is free and reads no tier; Pro-made team content is listed like any other.
- [x] **Technology Stack** — Elixir/Phoenix contexts (`Gallery`), LiveView, PostgreSQL 18 in Docker Compose, Gettext PT/EN, Google identity reused, mise for toolchains; no stack row changed.
- [x] **Repository language** — all artifacts in en-US; Portuguese only in `priv/gettext` and the catalog JSON.
- [x] **Workflow gates** — no full browser suite in session: quickstart lists `test:only` runs and `scripts/check.sh fast` last; new spec `gallery-visitor-list.spec.ts` lands in the `gallery` group (prefix), landing specs stay in `account`; route change gets registry + audit tasks; wave 010 launch conditions (report response time recorded, rights of team content named after commercial methods checked) remain operator gates in `docs/operations/go-live-runbook.md`, not tasks, and block neither planning nor building.

**Post-design re-check (after Phase 1)**: all gates still pass. The data model adds no data at all;
contracts keep every write behind `%Scope{}`; the 429 answer carries no plan content; no new
component or variant (the visitor header's "Start free" is the documented `primary-button` on the
gallery list, its only accent fill, and the documented `outline-button` on the spec 059 plan pages,
whose one accent fill stays `#visitor-copy` / `#plan-sign-in-required-action` (research R-06), so
no deviation and no `ACCENT_EXCEPTIONS` entry; the landing cards are the documented gallery card).

### Screens touched (Principle VIII, Workflow)

| Screen | Picture | Sources |
|---|---|---|
| Gallery (`/gallery`) — visitor state: public chrome with "Sign in" + "Start free", no "Yours", no account actions; visitor empty / no-results / load-error / too-many-requests states | `docs/system-design/screens/gallery.png` (list), `sign-in.png` (public chrome) | 03 §20; 02 §2 (buttons); 04 system states; `06-screens.md` § 8 composition |
| Published plan, Gallery exercise (spec 059 routes) — "Start free" added to the visitor chrome | `docs/system-design/screens/published-plan.png` | 03 §21–22; 02 §2 |
| Landing (`/`, `/pt-BR`) — "Planos prontos" with up to three team cards and CTA to `/gallery`; remove the corresponding entry from the "not built" list | `docs/system-design/screens/landing.png` | 05 brand; 03 §20 card; `06-screens.md` landing deviations |

## Project Structure

### Documentation (this feature)

```text
specs/060-public-gallery-list/
├── plan.md              # This file
├── research.md          # Phase 0: R-01..R-11
├── data-model.md        # Phase 1: reader-visible set, limiter buckets (no migration)
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── http-routes.md   # /gallery session + gate, landing section, sign-in hand-off
│   ├── contexts.md      # Gallery, PublicPlanLimiter, GalleryListGate, Layouts.visitor, GalleryLive
│   └── ui.md            # DOM ids, catalog, accessibility, design-system records
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
└── gallery.ex                         # reader-aware list_plans/4, count_plans/3, any_plans?/1; landing_plans/2

lib/fretmonk_web/
├── router.ex                          # :gallery_list pipeline + live_session; /gallery out of :frame
├── public_plan_limiter.ex             # hit(bucket, address); buckets :plan_page, :gallery_list
├── plugs/
│   ├── gallery_list_gate.ex           # NEW: count opening, 429 when over
│   └── public_plan_gate.ex            # uses shared rate-limited response, hit(:plan_page, …)
├── controllers/
│   ├── public_plan_html.ex            # shared rate_limited rendering (if extracted here)
│   ├── page_controller.ex             # landing assigns :landing_plans
│   └── page_html/landing.html.heex    # #plans: cards + CTA to /gallery
├── components/
│   ├── layouts.ex                     # visitor/1: #visitor-start-free
│   └── gallery_components.ex          # plan_card reused (no change expected)
└── live/
    └── gallery_live.ex                # nil scope, visitor layout, sign_in_href, history entries

priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po   # landing.plans.cta text
docs/system-design/06-screens.md                  # Gallery, Published plan, Gallery exercise, Landing rows
docs/system-design/strings.{en-US,pt-BR}.json     # landing.plans.cta, if mirrored there

test/fretmonk/gallery_test.exs
test/fretmonk_web/public_plan_limiter_test.exs
test/fretmonk_web/plugs/gallery_list_gate_test.exs          # NEW
test/fretmonk_web/plugs/public_plan_gate_test.exs
test/fretmonk_web/live/gallery_live_test.exs                # signed-out redirect test replaced
test/fretmonk_web/live/gallery_visitor_live_test.exs        # NEW
test/fretmonk_web/landing_test.exs
test/fretmonk_web/controllers/page_controller_test.exs

e2e/tests/gallery-visitor-list.spec.ts                      # NEW (gallery group)
e2e/tests/gallery-conformance-audit.spec.ts                 # + /gallery as visitor
e2e/tests/landing.spec.ts                                   # plans CTA → /gallery
```

**Structure Decision**: Phoenix monolith, existing layout. Domain logic stays in the `Fretmonk.Gallery`
context (`lib/fretmonk/`), web concerns in `lib/fretmonk_web/` (router, plugs, live, components,
controllers), tests mirror them under `test/fretmonk/` and `test/fretmonk_web/`, browser specs in
`e2e/tests/` grouped by `e2e/groups.json` (`gallery-*` → `gallery` group; `landing*` → `account`
group). No new directory.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| New `live_session :gallery_list` (signed-in navigation from `/practice`, `/plans`, … to `/gallery` becomes a full page load) | `on_mount` is per live session; `/gallery` needs an optional scope while the rest of `:frame` must keep requiring one, and the address must not change (FR-001); the full load is also what the opening limit counts (FR-021) | Making `:frame` optional moves the auth gate into seven other LiveViews; putting `/gallery` in `:gallery_plan` would let list → plan navigate live and bypass `PublicPlanGate` (spec 059 status/limit contracts) |
| Filter changes (level/topic/source) add history entries for signed-in users too (the one exception FR-012 records) | US1 scenario 8 requires Back to restore the previous filters; one screen serves both readers | Per-reader history behavior would make the same screen behave differently by session for no user benefit |
