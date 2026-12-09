# Quickstart: Multiple Plans and the Active Plan

**Feature**: `010-multiple-plans` | **Plan**: [plan.md](./plan.md) | Contracts:
[plans-context-delta](./contracts/plans-context-delta.md),
[plan-sync-protocol-delta](./contracts/plan-sync-protocol-delta.md),
[ui-plan-list](./contracts/ui-plan-list.md), [http-routes](./contracts/http-routes.md) |
Data: [data-model.md](./data-model.md)

Validation guide: how to prove the feature works end to end. It contains no implementation.

## Prerequisites

```bash
mise install                    # Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 (mise.toml)
docker compose up -d --wait db  # PostgreSQL 18 on localhost:5432, returns once pg_isready passes
mix setup                       # deps, ecto.create/migrate (includes support_multiple_plans), assets
npm --prefix assets ci && npm --prefix e2e ci   # @playwright/test pinned to 1.65.2
```

Database inspection uses the container, never a host client:
`docker compose exec db psql -U postgres guitar_ritual_dev`.

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover
```

Expected: exit code 0.

## 2. Migration of existing data (FR-013)

```bash
MIX_ENV=test mix test test/guitar_ritual/plans/migration_test.exs
```

Expected: a user with the single 005 plan ends with that plan `active = true`, same name, same
blocks; the partial unique index refuses a second active row for the same user
(`plans_user_id_active_index`); two plans for one user are now accepted.

Manual inspection on a dev database migrated from the previous wave:

```bash
docker compose exec db psql -U postgres guitar_ritual_dev \
  -c "SELECT user_id, count(*) FILTER (WHERE active) AS active, count(*) FROM plans GROUP BY user_id;"
```

Expected: `active` is 1 for every user that had a plan before migrating.

## 3. Server checks (ExUnit)

```bash
mix test test/guitar_ritual/plans/management_test.exs   # create (named/default, first plan active, later not), rename, duplicate (blocks/tools/notes copied, independence both ways, no history), delete (cascade, sessions kept with plan_id NULL, tempo untouched, no auto-activation), activate (exactly one), name rules, limit 100, request-id replay returns first result
mix test test/guitar_ritual/plans/concurrency_test.exs  # parallel activations → one active; parallel creates at 99 plans → exactly 100; double request id → one plan
mix test test/guitar_ritual/plans/ownership_test.exs    # every function with a foreign/missing/malformed plan id → same not-found; foreign activation refused; foreign request-id collision → :gone
mix test test/guitar_ritual/plans_test.exs              # apply_change requires plan_id; change to plan A never touches plan B; :plan_gone after delete; list order (active first, accent/case-free, creation time)
mix test test/guitar_ritual/practice_test.exs           # open builds from active plan only; switch mid-day → new blocks pending, earlier sessions kept; no active → :no_plan; fact with non-active own plan keeps plan_id; deleted/foreign → NULL, still recorded
mix test test/guitar_ritual/exercises_test.exs          # deleting an exercise used in two plans: count covers both, blocks removed from both
mix test test/guitar_ritual/plans/performance_test.exs  # 100 plans: list/activate/duplicate within budget (SC-004)
mix test test/guitar_ritual_web/live/plan_live_test.exs # list, badges, aria-current, /plan/:id selection, foreign id → not-found + fallback, every event of ui-plan-list.md § 3, validation messages, limit message, failure message, practice-today labels
mix test test/guitar_ritual_web/live/practice_live_test.exs   # :no_plans / :no_active / :active states and their links
mix test test/guitar_ritual_web/plans_logging_test.exs  # plan names never appear in logs for any new event
```

## 4. Client checks (Vitest)

```bash
npm --prefix assets test -- plan_sync plan_board leave_guard practice_session
```

Expected: every change and `load` carries the board's `plan_id`; `plan_gone` drops the whole queue,
shows the message and pushes `refresh_plans`; the leave guard replays a patch link with `patch`;
a saved day state whose block ids all belong to another plan yields all-pending blocks and a valid
focus.

## 5. Browser checks (Playwright, `MIX_ENV=e2e`)

```bash
npm --prefix e2e test -- plans-list plans-create plans-duplicate plans-delete plans-practice plans-leave plans-a11y plans-performance
```

| Spec | Proves (spec reference) |
|---|---|
| `plans-list.spec.ts` | US1 #1–#3, #5, #7, #8: list with active badge, select vs activate, header "Not active" + Make active, practice-today label, reload keeps `/plan/:id` |
| `plans-practice.spec.ts` | US1 #2, #6; US4 #3: Practice uses the active plan; switch after partial session; no-active message → `#practice-choose-plan` → one click "Make active" (SC-007) |
| `plans-two-tabs.spec.ts` | US1 #4; edge cases: two tabs activating → one active; delete in tab A then activate/edit in tab B → not-found / plan-deleted message |
| `plans-create.spec.ts` | US2 #1–#4: named create (seven rest days, selected, active unchanged), first plan active, blank/over-limit name messages, rename |
| `plans-duplicate.spec.ts` | US3 #1–#4: copy contents, selected, not active, edits independent both ways, 100-char name trimmed |
| `plans-delete.spec.ts` | US4 #1, #2, #4–#6: confirmation names plan (+ active note), cancel, delete active → notice, history kept, last plan → empty state |
| `plans-leave.spec.ts` | FR-014: unsaved block change + click another plan → 005 dialog; Stay keeps; Leave anyway switches; change never lands in the other plan |
| `plans-limits.spec.ts` | FR-006a: at 100 plans create/duplicate refused with the limit message |
| `plans-performance.spec.ts` | US2 #5, SC-004: 50 seeded plans all listed; each action feedback < 2 s |
| `plans-a11y.spec.ts` | FR-017: axe clean, keyboard-only flow, 44 px targets, 320 and 1920 px, PT and EN text |

Existing 005/006 specs (`plan-*.spec.ts`, `practice-*.spec.ts`) must keep passing unchanged except
where they used the old single-plan helpers (`e2e/support/plans.ts` gains the `name`/`active`
seed options).

## 6. Smoke walkthrough (optional, dev server)

```bash
mix phx.server   # http://localhost:4000, sign in via the simulated provider in dev
```

1. Open **Plan**: the existing plan is listed with "Active".
2. **New plan** → "Gig in March" → it is selected with seven rest days; "Practice today" names the
   active plan.
3. **Make active** on "Gig in March" → badge moves; open **Practice** → today's blocks come from it.
4. **Duplicate** → "Copy of Gig in March" selected, rename form open.
5. **Delete** the active plan → confirmation mentions it is active → after confirming, the notice
   asks to choose a plan; **Practice** shows the no-active-plan message with the link back.
