# Implementation Plan: Public plan pages for visitors

**Branch**: `feature/059-public-plan-pages` | **Date**: 2026-12-27 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/059-public-plan-pages/spec.md` (wave 010, feature 001 `public-plan-pages`).

## Summary

Open the four existing plan addresses (`/gallery/plans/:key`, its exercises,
`/gallery/publications/:id`, its exercises) to people with no session, without a second address,
while the gallery list stays behind sign-in. The routes move from `live_session :frame` into a
new `live_session :gallery_plan` with an optional scope (`UserAuth.mount_current_scope`); the same
`GalleryPlanLive` and the same body components render the content, so visitor and signed-in
content is identical by construction, and only the chrome and the account actions differ (copy
and report become links to sign-in with a sanitized `return_to` to the same page).

Community publications gain a one-way **reach** (`signed_in` → `public`) and the moment of
agreement, stored as two columns on `publications`; existing rows backfill to `signed_in`, new
publishes, republishes and updates after the notice set `public`, and a new owner-only
`Publications.make_public/3` widens one publication. Team withdraw/restore never touch reach. A
plug in the new pipeline enforces a 60-per-minute sliding-window limit per client address
(in-node ETS, address from `remote_ip` or one operator-configured hosting header) and sets the
404 / 429 statuses, `no-store` caching and `x-robots-tag: noindex` on the not-available and
sign-in-required answers. Publish, update and "Make public" screens show the "anyone on the
internet" notice; the privacy page and the data export are extended. Details: [research.md](./research.md).

**Assumptions recorded** (headless; no question asked):

- The visitor page reuses `GalleryPlanLive` (spec left it to the plan). Rejected: a separate
  visitor LiveView — it would duplicate the body and risk FR-007 drift.
- Navigating from `/gallery` to a plan now crosses live sessions (full page load). Accepted:
  content and actions for signed-in users are unchanged (FR-007); see Complexity Tracking.
- An open page is not pushed a withdrawal; the next request (reload, exercise, return) shows
  "plan not available" (FR-019 "next request"). Rejected: PubSub push — not required, extra moving part.
- The back link of a visitor page keeps pointing to `/gallery`, which asks for sign-in until
  feature 002. Rejected: hiding it — the audit requires a back link above the `h1`.

## Technical Context

**Language/Version**: Elixir 1.20.5 / Erlang OTP 28.5 (pinned in `mise.toml`); TypeScript on Node 24.23 for assets and Playwright

**Primary Dependencies**: Phoenix 1.8, Phoenix LiveView 1.1, Ecto SQL 3.13 / Postgrex, Gettext 1.0, Oban 2.20 (unchanged use), Req (not used here); no new dependency

**Storage**: PostgreSQL 18 (Docker Compose service `db`, localhost:5432, `pg_isready` healthcheck; `psql`/`pg_dump` via `docker compose exec db`); two new columns on `publications`; rate-limit hits in an in-memory ETS table only

**Testing**: ExUnit + `Phoenix.LiveViewTest` + LazyHTML (contexts, plug, limiter, LiveViews); Playwright 1.65.2 (`@playwright/test` pinned to the image) targeted with `npm --prefix e2e run test:only`; `scripts/check.sh fast` as final gate

**Target Platform**: one Phoenix node on Fly.io (region `gru`) + PostgreSQL; modern desktop and mobile browsers

**Project Type**: web application (Phoenix monolith with LiveView and TypeScript hooks)

**Performance Goals**: a plan page dead render adds at most one indexed lookup (`access/2`) and one ETS operation; ETS hit check O(log n) per request; target scale 1,000 users / 100 concurrent (constitution)

**Constraints**: 60 openings per 60 s per address (configurable in one place), 30/min always served; withdrawal effective on the next request; no visitor record beyond the 60 s window; no new address; no indexing/preview metadata (feature 003)

**Scale/Scope**: 4 existing routes opened, 1 migration, ~4 changed LiveViews/templates (`GalleryPlanLive`, `PublishPlanLive`, `PlanLive`, privacy page), 1 plug, 1 GenServer, 1 address module, 1 controller view for 429, catalog strings PT+EN, ~3 new Playwright specs

Google sign-in is not changed: the popup OIDC flow (scopes `openid email profile`, callback
`/auth/google/callback`, `GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET` at runtime, configurable
endpoints, simulated provider in dev/test/e2e only) is reused as is; this feature only passes it a
sanitized `return_to`.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.* Constitution 1.9.0.

- [x] **I. Practice never stalls** — N/A for behavior: no practice session, timer, metronome or offline queue is involved; plan pages are read-only. The service worker is untouched, and failure states (not available, too many requests, offline banner) say what happened without codes.
- [x] **II. Durable data on the server** — publications and reach live in PostgreSQL; every write (`make_public`, publish, update, copy, report) still requires the owner's `%Scope{}`; a visitor (`nil`) reaches only `Gallery` read functions that return team plans and `public` publications (R-02).
- [x] **III. Timing and audio accuracy** — N/A: no timing or audio code changes; exercise players on the page are the existing read-only components.
- [x] **IV. Privacy and untrusted content** — visitors see only listed team plans and `public` publications; `signed_in` publications return an atom with no data (FR-017); reach widens only by the author's confirmed action after the notice; no email, ids, notes, tempo log or recordings in the snapshot (asserted); no visitor account, id or feature-use event; limiter keeps only addresses for 60 s in memory; author text stays escaped plain text; privacy page updated.
- [x] **V. Accessible and bilingual** — all new text in Gettext PT+EN; visitor language from `accept-language` carried to the socket (R-09); new states use existing components with 44-pt targets, one `h1`, visible labels; layout specs at 320/1440 and the AA audit cover the visitor routes.
- [x] **VI. Agnostic specs, simplest solution** — technical choices only here; ETS limiter and two columns instead of new services or tables; one node, no new dependency. Deviation (new live session) justified in Complexity Tracking.
- [x] **VII. Autonomous development** — built by the autonomous tool; plan, data model and contracts are concrete enough for `tasks`/`analyze`; operator-only checks go to Pre-merge manual verification.
- [x] **VIII. Design system conformance** — screens and sources listed below; new states (visitor chrome, sign-in required, too many requests, Make public confirmation, notices) recorded in `06-screens.md` § 2 rows and § 8; only `--fm-*` tokens; registry and runtime audit tasks required.
- [x] **IX. Free practice, fair Pro** — reading, copying and reporting stay free; nothing reads the tier; Pro-made content is shown in full to visitors.
- [x] **Technology Stack** — Elixir/Phoenix contexts (`Gallery`, `Publications`), PostgreSQL, LiveView for the CRUD screens, Gettext PT/EN, Google identity reused, Fly.io single node; no stack row changed.
- [x] **Repository language** — all artifacts in en-US; PT strings only in `priv/gettext`.
- [x] **Workflow gates** — no full browser suite scheduled; quickstart lists `test:only` commands and `scripts/check.sh fast` last; route changes get registry + audit tasks; wave 010 launch conditions (report response time, rights check of team content named after commercial methods) recorded in `docs/operations/go-live-runbook.md` as operator gates, not tasks.

**Post-design re-check (after Phase 1)**: all gates still pass. The data model adds no personal data beyond `made_public_at`; the contracts keep every write behind `%Scope{}`; the 429/404 pages carry no plan content; no new component variant is needed (notice region, outline/accent buttons and links are documented components).

### Screens touched (Principle VIII, Workflow)

| Screen | Picture | Sources |
|---|---|---|
| Published plan (`/gallery/plans/:key`, `/gallery/publications/:id`) — visitor chrome, sign-in-required, too-many-requests states | `docs/system-design/screens/published-plan.png` | 03 §21–22, §28.7; 02 §2 (buttons/links); 04 notice region and system states; `Layouts.public` chrome as on `sign-in.png` |
| Gallery exercise (`…/exercises/:template_key`, `…/exercises/:ref`) — visitor chrome | none; composition in `06-screens.md` § 8 (updated) | 03 §21, §13.7, §28.7; 02 §2.4 |
| Publish plan (`/plan/:id/publish`, `/plan/:id/publish/update`) — public notice, update-makes-public notice | none; composition in `06-screens.md` § 8 (updated) | 03 §24, §21; 02 §2.1, §3, §5; 04 notice region |
| Plan (`/plan/:id`) — reach text, Make public + confirmation | `docs/system-design/screens/plan.png` | 03 §24 (publication area), §1; 04 confirmation in notice region (as Withdraw) |
| Privacy (`/privacy`, `/pt-BR/privacy`) — one paragraph | existing row in `06-screens.md` | 04 text page pattern |

## Project Structure

### Documentation (this feature)

```text
specs/059-public-plan-pages/
├── plan.md              # This file
├── research.md          # Phase 0 (R-01 … R-14)
├── data-model.md        # Phase 1: publications.reach, made_public_at, limiter store
├── quickstart.md        # Phase 1: run and validation guide
├── contracts/
│   ├── http-routes.md   # router, pipeline, statuses, headers, return_to, client address
│   ├── contexts.md      # Gallery / Publications / UserAuth / limiter function contracts
│   └── ui.md            # screens, states and DOM ids
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── gallery.ex                         # access/2; nil-reader clauses; :sign_in_required
├── publications.ex                    # make_public/3; reach on publish/republish/update; publish_state reach
├── publications/publication.ex        # reach, made_public_at, make_public_changeset/2, constraints
├── data_export.ex                     # "publications" section with reach
└── application.ex                     # start FretmonkWeb.PublicPlanLimiter
lib/fretmonk_web/
├── router.ex                          # :public_plan pipeline, live_session :gallery_plan
├── endpoint.ex                        # socket connect_info: peer_data
├── user_auth.ex                       # on_mount(:mount_current_scope), visitor_session/1
├── client_address.ex                  # new
├── public_plan_limiter.ex             # new GenServer + ETS
├── plugs/public_plan_gate.ex          # new: limit, status, headers
├── controllers/public_plan_html.ex    # new: 429 page (+ public_plan_html/ template)
├── components/layouts.ex              # visitor chrome (public_chrome + Sign in link), noindex meta
├── components/gallery_components.ex   # visitor? attr, sign_in_required/1, rate_limited/1
├── live/frame_hooks.ex                # tolerate nil scope
├── live/gallery_plan_live.ex          # nil scope, live-nav hit counting, visitor actions
├── live/publish_plan_live.ex          # public notices
├── live/plan_live.ex                  # reach text, Make public confirmation
├── components/publish_components.ex   # public notice regions
├── components/plan_components.ex      # publication reach + Make public
└── controllers/page_html/privacy.html.heex # privacy paragraph
priv/repo/migrations/<ts>_add_reach_to_publications.exs
priv/gettext/{en,pt_BR}/LC_MESSAGES/*.po
config/config.exs, config/runtime.exs  # limiter defaults; CLIENT_IP_HEADER
docs/system-design/06-screens.md       # registry rows + § 8 compositions
docs/operations/production-config.md, go-live-runbook.md, fly.toml (CLIENT_IP_HEADER)
test/fretmonk/{publications,gallery,moderation,data_export}_test.exs
test/fretmonk_web/{public_plan_limiter,client_address}_test.exs
test/fretmonk_web/live/{gallery_plan_visitor_live,gallery_plan_live,publish_plan_live,plan_live}_test.exs
e2e/tests/gallery-visitor-read.spec.ts, gallery-visitor-return.spec.ts, publish-public-consent.spec.ts
e2e/tests/gallery-conformance-audit.spec.ts, design-conformance-layout.spec.ts (visitor routes)
```

**Structure Decision**: the existing Phoenix monolith layout is kept: domain logic in
`lib/fretmonk/` contexts (`Gallery` for reads, `Publications` for owner writes), web layer in
`lib/fretmonk_web/` (router, plugs, LiveViews, components), migrations in `priv/repo/migrations/`,
ExUnit in `test/`, Playwright in `e2e/tests/` (new specs land in the `gallery` and `community`
groups by name prefix, `e2e/groups.json` unchanged), design records in `docs/system-design/` and
operator docs in `docs/operations/`. All of these directories exist today.

## Phase 0 / Phase 1 outputs

- Phase 0: [research.md](./research.md) — every Technical Context item was resolved.
- Phase 1: [data-model.md](./data-model.md), [contracts/](./contracts/) (`http-routes.md`,
  `contexts.md`, `ui.md`), [quickstart.md](./quickstart.md).

## Pre-merge manual verification (to carry into tasks.md)

- Compare the visitor Published plan page with `published-plan.png` at 1440 and check at 320;
  record in `06-screens.md`.
- On the Fly.io deployment, confirm `CLIENT_IP_HEADER=fly-client-ip` yields distinct addresses
  for two networks (limit isolation), record in `docs/operations/`.
- Wave 010 launch conditions (report response time; rights check of team content named after
  commercial methods) recorded by the operator before go-live.

## Complexity Tracking

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| New `live_session :gallery_plan` (signed-in navigation `/gallery` → plan becomes a full page load) | `on_mount` is per live session; the plan pages need an optional scope while the rest of `:frame` must keep requiring one, and the addresses must not change (FR-001a) | Making `:frame` optional would move the gate into every other LiveView; a second visitor-only address is forbidden by FR-001a |
| In-node ETS rate limiter (GenServer) | FR-022 needs a per-address sliding window with no persistent visitor data (FR-024) | A DB table writes per anonymous view and persists addresses; a library dependency is unjustified for one node and ~60 lines |
