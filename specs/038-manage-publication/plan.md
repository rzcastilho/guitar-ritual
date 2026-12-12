# Implementation Plan: Update and Withdraw a Publication

**Branch**: `feature/038-manage-publication` | **Date**: 2026-12-12 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/038-manage-publication/spec.md` (backlog
`specs/autonomous/breakdown/006-community-gallery/002-manage-publication.md`)

## Summary

The author manages a plan published by 037 from the Plan screen. A new `status` column on
`publications` (`published`, `withdrawn_by_author`, `withdrawn_by_team`) and `withdrawn_at`
carry the lifecycle; every gallery read filters `status = 'published'`, so a withdrawal is
visible on the next request and copying a withdrawn publication answers "plan not available".
"Update publication" reuses `PublishPlanLive` and `PublishComponents` on a new
`/plan/:id/publish/update` action: same form (prefilled), same preview, same digest check, same
ledger idempotency (new action `update_publication`, not rate limited); it replaces the snapshot
and keeps `published_at`. "Withdraw from gallery" is an inline confirmation on the Plan screen
calling `Publications.withdraw/3` (ledger action `withdraw_publication`). Republishing reuses the
same row and id (counted in the 5-per-24 h limit, `published_at` reset, form prefilled).
"Unpublished changes" is derived on read by building the snapshot as publishing would now and
comparing it (JSON-normalized) with the stored document; the Plan screen and `/plans` show it
and the "Published" mark as text tags. Deleting a published plan withdraws its publication in
the same transaction, and a new check constraint forbids a published row without a source plan;
the migration moves 037's orphans to `withdrawn_by_author`.

Assumptions taken where the spec leaves a choice (rejected alternatives in research.md):

- The update flow lives at `/plan/:id/publish/update` (same LiveView, `:update` action) rather
  than a new LiveView or the same address as publishing (R-11).
- The withdraw confirmation is a server-driven inline notice with Cancel and an armed
  danger-variant confirm, not the two-press delete hook or a modal (R-12).
- "Unpublished changes" compares documents on read instead of storing a content hash, so 037
  rows need no backfill (R-04). A snapshot build error (plan emptied, media now invalid) counts
  as "changed".
- Publication actions are not added to `/plans` rows (spec: Plan screen only); the deviation
  from 03 §23 is recorded in `06-screens.md` (R-14).
- Migration `down` deletes non-published rows so they cannot reappear publicly (R-10).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5 (`mise.toml`); no TypeScript change
(no hook touched; the existing two-press delete hook only receives new `data-*` text); Node
24.23 (`mise.toml`) for the asset build and Playwright.

**Primary Dependencies**: Phoenix 1.8 + Phoenix LiveView 1.2 (versions in `mix.lock`),
Ecto/Postgrex, Jason (already a dependency; used for JSON normalization), Gettext. Oban is
present but not used: every transition is synchronous. No new dependency.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, `localhost:5432`,
`pg_isready` healthcheck, `docker compose up --wait db`); `psql`/`pg_dump`/`pg_restore` through
`docker compose exec db`. One migration `add_publication_status` (data-model.md § 2).

**Testing**: ExUnit (`Fretmonk.DataCase`, `FretmonkWeb.ConnCase`, `Phoenix.LiveViewTest`,
`LazyHTML`); Playwright 1.65.2 (`e2e/`, `@playwright/test` pinned to `1.65.2`) for journeys,
accessibility, layout at 320/1440, registry and conformance audit; `mix precommit` as final gate.

**Target Platform**: one Linux application node + managed PostgreSQL; evergreen browsers
320–1920 points wide.

**Project Type**: Phoenix web application (single Mix project: `lib/`, `assets/`, `priv/`,
`test/`, `e2e/`).

**Performance Goals**: withdrawal visible to every user on their next request (SC-002, no cache);
update flow under 1 minute (SC-001); withdraw + republish under 3 minutes (SC-007); `/plans`
marks in a fixed 4 queries regardless of plan count (R-05).

**Constraints**: snapshot shown publicly is unchanged until an update is confirmed (FR-004,
SC-003); update/withdraw never touch other users' copies (FR-013); owner-only (FR-015);
idempotent per request id; all strings in PT and EN; user text escaped.

**Scale/Scope**: ≤ 1,000 users, ≤ 100 concurrent; ≤ 100 plans per user; 1 new route, 3 changed
screens (Plan, My plans, Publish plan), 1 migration, no new table.

All Technical Context items are resolved; research.md R-01 … R-18 records each decision.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.5.0. Result before Phase 0: **PASS**. Result after Phase 1: **PASS** (no change).

- [x] **I. Practice never stalls** — N/A: no practice-session, offline-queue or session-fact code
  is touched; `/practice` and the practice engine are unchanged.
- [x] **II. Durable data on the server; owner checks** — publication state lives only in
  PostgreSQL; `update_publication/4`, `withdraw/3`, `publish/4` and the read models scope by
  `scope.user.id` and lock the owned plan, so a foreign id is `:not_found` with nothing written
  (FR-015); other users reach content only through `published` publications.
- [x] **III. Timing and audio accuracy** — N/A: no metronome, timer, tuner, clip or recorder
  code changes; media appear only as links in read-only previews.
- [x] **IV. Privacy and untrusted content** — the update reuses the 037 allow-list snapshot
  builder (no notes, tempo log, sessions, recordings or email), withdrawn content is visible to
  no one but the author's republish prefill, author shown by display name only, all new text via
  escaped HEEx (no `raw/1`, XSS spec extended), media re-validated on update; reporter identity
  N/A (006/003).
- [x] **V. Accessible and bilingual** — "Published" and "Unpublished changes" are text tags
  (not color), the withdraw panel is a labelled region that receives focus and returns it on
  cancel, results use `role="status"`/`role="alert"`, all controls keyboard-operable with
  44-point targets checked at 320/1440; every new string is a gettext key in PT and EN
  (contracts/ui.md § 6), no hard-coded text.
- [x] **VI. Agnostic specs; simplest solution** — technical decisions only here and in
  research.md; one column plus a predicate, derived comparison instead of stored flags, reuse of
  the 037 LiveView and ledger; no queue, cache or new table.
- [x] **VII. Autonomous development** — plan, contracts and quickstart are self-sufficient for
  `tasks`/`implement`; manual 1440-point comparisons are routed to "Pre-merge manual
  verification", not to tasks.
- [x] **VIII. Design system conformance** — screens and sources named in the table below; only
  `--fm-*` tokens and documented components (outline tag, notice, secondary/outline buttons,
  danger-on-confirmation variant only on the armed confirm, text link); one accent fill per page
  unchanged ("Practice today" on Plan; the confirm button on the update preview, as on publish);
  new route added to the registry row and the runtime conformance audit; deviations recorded in
  `06-screens.md`; no new component variant; durations through the existing formatters.
- [x] **Technology Stack** — Elixir + Phoenix contexts, LiveView for Plan/My plans/Publish
  screens, PostgreSQL (existing full-text search untouched apart from the status filter),
  Gettext PT/EN; no deviation.
- [x] **Repository language** — all artifacts in en-US; Portuguese only in
  `priv/gettext/pt_BR`.
- [x] **Workflow gates** — tooling already declared in `.autonomous.toml`/`mise.toml`/
  `compose.yaml`; server domain logic covered by ExUnit; the registry/audit task per touched
  route is required in tasks; wave 006 public release stays gated on 006/003 and 006/004 (no
  feature flag, per spec).

### Screens touched (Principle VIII, workflow rule)

| Screen | Route | Picture | Builds from |
|---|---|---|---|
| Plan (changed) | `/plan/:id` | `docs/system-design/screens/plan.png` | 03 §1–4; 02 §1.1 (secondary, outline, danger on confirmation), §6.5 (text link), §8 (notice, tag), §11 |
| My plans (changed) | `/plans` | `docs/system-design/screens/my-plans.png` | 03 §23 (plan list row tags, delete confirmation); 02 §8 (tag), §1.4 (two-step destructive) |
| Publish plan (changed: update action, republish prefill) | `/plan/:id/publish`, `/plan/:id/publish/update` (new) | none — composition in `06-screens.md` §8 (037) | 03 §24 (publish panel, "Update the publication of …" heading), §21, §1, §15; 02 §2.1, §3, §5, §6.4, §7, §8 |
| Published plan / Gallery (behavior only) | `/gallery`, `/gallery/publications/:id` | `gallery.png`, `published-plan.png` | unchanged components; withdrawn → existing unavailable state |

`06-screens.md` updates: "Publish plan" row gains `/plan/:id/publish/update` and the states
"update preview", "not published any more", "republish prefilled"; "Plan" row gains the states
published / unpublished changes / withdraw confirmation / withdrawn-by-team (no actions); "My
plans" row: "Published in the gallery" and "Unpublished changes" tags built, publication row
actions and "Removed from the gallery by the team" still omitted (actions on the Plan screen per
spec; team tag is 006/004), delete hint for published plans.

## Project Structure

### Documentation (this feature)

```text
specs/038-manage-publication/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-18
├── data-model.md        # Phase 1: status column, checks, ledger actions, transitions
├── quickstart.md        # Phase 1: run and validation guide
├── contracts/
│   ├── contexts.md      # Publications, Gallery, Plans function contracts
│   └── ui.md            # routes, screens, DOM ids, events, catalog keys
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── publications.ex                      # CHANGED: publish_state (status, changed?), marks/1, change_form prefill,
│                                        #          preview_update/3, update_publication/4, withdraw/3,
│                                        #          withdraw_for_plan_deletion!/1, republish in publish/4
├── publications/
│   ├── publication.ex                   # CHANGED: status (Ecto.Enum), withdrawn_at, update/republish/withdraw changesets
│   └── snapshot.ex                      # CHANGED: normalize/1 (JSON round trip) for the comparison
├── gallery.ex                           # CHANGED: status == :published in community_cards, any_plans?, publication_query
└── plans.ex                             # CHANGED: delete_plan withdraws the publication in its transaction

lib/fretmonk_web/
├── router.ex                            # CHANGED: live "/plan/:id/publish/update", PublishPlanLive, :update
├── live/plan_live.ex                    # CHANGED: withdraw events, withdraw_confirm?, status messages
├── live/plans_live.ex                   # CHANGED: merge Publications.marks/1; tags; delete hint for published rows
├── live/publish_plan_live.ex            # CHANGED: :update action, republish mount, new refusals
├── components/plan_components.ex        # CHANGED: header states, unpublished-changes tag, withdraw panel
└── components/publish_components.ex     # CHANGED: update heading, note and confirm label

priv/repo/migrations/<ts>_add_publication_status.exs   # NEW (mix ecto.gen.migration add_publication_status)
priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}   # CHANGED
docs/system-design/06-screens.md         # CHANGED: registry rows, states, deviations

test/fretmonk/{publications_test.exs,gallery_test.exs,plans_test.exs}                      # CHANGED
test/fretmonk_web/live/{plan_live_test.exs,plans_live_test.exs,publish_plan_live_test.exs,gallery_plan_live_test.exs}  # CHANGED
e2e/tests/publication-{update,withdraw,delete-plan,manage-a11y}.spec.ts                   # NEW
e2e/tests/publish-xss.spec.ts            # CHANGED: update step
e2e/support/{conformance.ts,gallery.ts}  # CHANGED: update route in the audit; update/withdraw helpers
```

**Structure Decision**: single Phoenix project, as in every prior feature. Domain changes stay
in the existing `lib/fretmonk/publications.ex` and `lib/fretmonk/publications/` context (037),
with the gallery filter in `lib/fretmonk/gallery.ex` and the deletion hook in
`lib/fretmonk/plans.ex`; web code in `lib/fretmonk_web/live/` and
`lib/fretmonk_web/components/`; migration in `priv/repo/migrations/`; catalogs in
`priv/gettext/`; server tests in `test/fretmonk/` and `test/fretmonk_web/live/`; browser tests in
`e2e/tests/` with helpers in `e2e/support/`; design records in `docs/system-design/`. All of
these directories exist today.

## Phase 0 and Phase 1 outputs

- [research.md](research.md) — R-01 status column; R-02 gallery filter; R-03 withdraw vs. copy
  locking; R-04/R-05 unpublished-changes comparison and its cost; R-06 update transaction; R-07
  withdrawal; R-08 republish reuses the row; R-09 plan deletion; R-10 migration and backfill;
  R-11 update screen; R-12 withdraw confirmation; R-13 Plan states; R-14 `/plans`; R-15
  strings; R-16 untrusted text; R-17 tests; R-18 out of scope.
- [data-model.md](data-model.md), [contracts/contexts.md](contracts/contexts.md),
  [contracts/ui.md](contracts/ui.md), [quickstart.md](quickstart.md).

### Notes for `tasks`

- Start with the migration and the gallery `status` filter (every story depends on them), then
  `publish_state`/`marks` (US1), update (US2), withdraw/republish (US3), plan deletion (US4).
- `/plan/:id/publish/update` gets a task adding it to the screen registry (`06-screens.md` §2)
  and to the runtime conformance audit (`e2e/support/conformance.ts`, both themes, 1440/320);
  `/plan/:id` and `/plans` audit entries are extended to the published state.
- The 1440-point comparison of the Plan screen (published, unpublished changes, withdraw panel),
  `/plans` tags and the update page goes under `### Pre-merge manual verification`.
- Concurrency tests (double confirm, update vs. withdraw, withdraw vs. copy) use two processes
  with `Ecto.Adapters.SQL.Sandbox` shared mode (or `Sandbox.allow/3`), not `Process.sleep/1`.

## Complexity Tracking

No constitution violation; nothing to justify. Recorded design choices a reviewer could
question:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Derived "unpublished changes" by rebuilding the snapshot on read | The spec defines it as "differs from the snapshot as publishing would build it now", including team exercises and language | A stored content hash still needs the same build to compare, plus a backfill computed in Elixir for 037 rows |
| `publications_published_has_source` check constraint | Turns FR-019's invariant into a database guarantee; a delete path that forgets to withdraw fails loudly | Relying only on `Plans.delete_plan/3` leaves account- or future-path orphans undetected |
| Partial list-order index `WHERE status = 'published'` | Withdrawn rows accumulate (kept until account deletion) and never appear in the list | Keeping the full index is harmless at this scale but indexes rows no query reads |
