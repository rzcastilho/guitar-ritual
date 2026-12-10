# Quickstart: validating Copy Plan to My Account

**Feature**: `012-copy-plan` | Contracts: [contexts.md](./contracts/contexts.md),
[ui-copy.md](./contracts/ui-copy.md) | Data: [data-model.md](./data-model.md)

This guide lists how to prove the feature works end to end. It is not an implementation guide.

## 1. Prerequisites

- Toolchain from `mise.toml` (Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0): `mise install`.
- PostgreSQL 18 from `compose.yaml`: `docker compose up -d --wait db` (returns once `pg_isready`
  passes). `psql` runs inside the container: `docker compose exec db psql -U postgres`.
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`.
- Playwright 1.65.2 browsers come with the image (`@playwright/test` pinned to `1.65.2`).

## 2. Database

```bash
mix ecto.migrate                       # applies <ts>_add_plan_copy_origin
MIX_ENV=test mix ecto.reset            # test database from scratch
mix ecto.rollback && mix ecto.migrate  # the migration is reversible
```

Expected: `plans.source_*`, `exercises.source_*` columns, `plans_origin_valid` accepts `gallery`,
`plan_changes_action_valid` accepts `copy`, new indexes present
(`docker compose exec db psql -U postgres -d guitar_ritual_dev -c '\d plans'`).

## 3. Run locally

```bash
mix phx.server
GUITAR_RITUAL_TEAM_TOKEN=grt_… mix content.push priv/content/plans.json   # 011 starter plans (token from mix team.identity.grant)
```

Sign in through the simulated Google provider (dev build), open **Gallery**, pick a plan.

## 4. Manual smoke path (optional, operator)

1. On `/gallery/plans/<key>` press **Copy to my account** → the question "Make “…” your active
   plan?" appears. Press **Yes** → `/practice` shows today's blocks from the copy (or the rest-day
   state).
2. Open **Plan**: the copy is active and shows "Copied from “…” by the team". Open **Exercises**:
   each copied exercise shows "your exercise" and "From the team".
3. Copy the same plan again → warning "You already have a copy of this plan"; **Copy again** →
   second plan; its exercises carry " (from the team)" (pt_BR: " (da equipe)").
4. Copy once more and answer **Not now** → the Plan screen opens on the copy, inactive; the
   previous active plan is unchanged.

## 5. Automated checks (all must pass)

```bash
MIX_ENV=test mix test test/guitar_ritual/plans/ready_copy_test.exs
MIX_ENV=test mix test test/guitar_ritual/plans/copy_ready_plan_test.exs
MIX_ENV=test mix test test/guitar_ritual_web/live/gallery_plan_live_test.exs
MIX_ENV=test mix test test/guitar_ritual_web/live/plan_live_test.exs test/guitar_ritual_web/live/exercises_live_test.exs
npm --prefix e2e test -- --grep "gallery-copy"   # or the gallery chain: npx playwright test --project=gallery*
mix precommit
scripts/check.sh                                  # format, warnings, gettext up to date, ExUnit, typecheck, Vitest, Playwright
```

## 6. Spec-to-test map

| Spec item | Verified by |
|---|---|
| US1 AS1, FR-002, FR-004, SC-002 | ExUnit: block count/day/position order/duration/tempos/tools equal; every block's exercise owned by user |
| US1 AS2, FR-010 Yes | LiveViewTest `#gallery-copy-yes` → redirect `/practice`, copy active; Playwright `gallery-copy-flow` |
| US1 AS3, FR-008 plan | LiveViewTest `#plan-origin` present for copy, absent for own plan |
| US1 AS4, FR-003, FR-008 exercise | ExUnit field equality vs template (pt text, no en, 10,000-char instructions); LiveViewTest `[data-role=team-origin]`, `#exercise-team-origin` |
| US1 AS5 | ExUnit: template in 3 blocks → 1 exercise, 3 blocks referencing it |
| US2 AS1–AS3, FR-010/011 | LiveViewTest `#gallery-copy-not-now` and dialog close → `/plan/:id`, copy inactive, previous active unchanged; no-plan user → no active plan; Playwright Esc path |
| US3 AS1–AS5, FR-009 | `ReadyCopy` unit tests (case/accents/spaces, numbering, 100 code points with multibyte graphemes, two templates with equal keys, templates not counted); ExUnit user's original untouched |
| US4 AS1–AS5, FR-012 | ExUnit `{:already_copied, _}` without `again`, copy with `again: true`, after rename still warns, after delete no warning; LiveViewTest `#gallery-copy-again-*` |
| US5 AS1–AS2, FR-006, SC-003 | ExUnit with each seam `:plan_copy_exercises`/`:plan_copy_plan`/`:plan_copy_blocks` → 0 new rows in `plans`, `exercises`, `plan_blocks`, `plan_changes`; next call succeeds; LiveViewTest failure message; Playwright via `/__test__/plans/fail-next-copy` |
| US5 AS3, FR-015, SC-006 | ExUnit same request id twice → 1 plan, `duplicate: true`; Playwright double click → 1 plan; offline-then-retry reuses stored id → 1 plan |
| US5 AS4, FR-005 | ExUnit at 100 plans → `{:limit, 100}`, nothing created; LiveViewTest message |
| US6 AS1–AS2, FR-007, SC-005 | ExUnit: `TeamContent.apply/2` updates plan + template → copy unchanged; user edits/renames/deletes copy and its exercises → gallery plan and template unchanged and still copyable |
| US6 AS3–AS4, FR-014, SC-007 | ExUnit: 10 copies then 11th `{:rate_limited, m}` with `m ≥ 1`; failures/refusals interleaved don't count; 9 + failures allow 10th; clock moved 60 min frees one; Playwright via `/__test__/plans/seed-copies` |
| FR-013, FR-016 | ExUnit unlisted / unknown / malformed key → `{:error, :not_found}`; LiveViewTest `#gallery-unavailable` + back link; two users copy concurrently → independent copies |
| FR-017, SC-004 | ExUnit snapshot of user's other plans, blocks, exercises, sessions, tempo entries before/after equal; no notes created |
| FR-018 | LiveViewTest names with `<script>` render escaped (`data-user-data`) |
| FR-019, SC-009 | Playwright keyboard-only flow + axe at 320 and 1920 px; catalog coverage test for new keys |
| SC-001 | Playwright: open plan → Copy → Yes → Practice start visible, ≤ 3 actions, < 60 s |
| SC-008 | ExUnit performance: 7 days × 30 blocks copied and returned in < 3 s |
| Edge: rate limit during warning | ExUnit: `already_copied` → seed 10 → `again: true` → `{:rate_limited, _}` |
| Edge: tempo entries stay with template | ExUnit: entries on template remain; copy has none |

## 7. Pre-merge manual verification (operator, not a task checkbox)

Visual polish of the button, dialogs and origin line on a phone-width screen; results recorded in
the PR description.
