# Quickstart: validating the Weekly plan (005-weekly-plan)

A run guide proving the feature works end to end. Contracts:
[plans-context.md](./contracts/plans-context.md),
[plan-sync-protocol.md](./contracts/plan-sync-protocol.md),
[http-routes.md](./contracts/http-routes.md), [ui-plan-screen.md](./contracts/ui-plan-screen.md).
Data: [data-model.md](./data-model.md). Decisions: [research.md](./research.md).

## Prerequisites

- Toolchains from `mise.toml` (`mise install`): Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0.
- Database: `docker compose up -d --wait db` (PostgreSQL 18 on `localhost:5432`, returns once
  `pg_isready` passes). Inspect with `docker compose exec db psql -U postgres guitar_ritual_dev`.
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci` (Playwright 1.65.2
  browsers come from the image). No new packages (R-20).
- Migrate: `mix ecto.migrate` (creates `plans`, `plan_blocks`, `plan_changes`).

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover
```

Expected: every step exits 0.

## 2. Server checks (ExUnit)

```bash
mix test test/guitar_ritual/plans_test.exs                 # create idempotent (2 calls → 1 row); every op; contiguous positions; 30/day cap; validation table (0,3,7,125 / 39,241,60.5 / 2,001 chars / tuner refused); ledger dedupe (same change id twice → applied once, duplicate: true); gone cases; LWW per field; seeding from exercise defaults and no leak to exercise/other blocks (SC-005)
mix test test/guitar_ritual/plans/constraints_test.exs     # every CHECK and the deferrable unique constraint reject bad rows inserted directly
mix test test/guitar_ritual/plans/ownership_test.exs       # foreign/missing plan, block, exercise → same not-found/gone (FR-019)
mix test test/guitar_ritual/plans/workers/prune_changes_test.exs   # rows > 7 days deleted, newer kept
mix test test/guitar_ritual/exercises_test.exs             # delete exercise used in 3 blocks → exercise + exactly 3 blocks gone (SC-007)
mix test test/guitar_ritual_web/live/plan_live_test.exs    # #plan-empty, #create-plan twice → one plan; load reply; change replies via render_hook + assert_reply (ok/invalid/full/gone/retry with FaultInjection); library search/filter/#library-empty/#library-no-results/#library-clear-filters; #library-new-exercise href
mix test test/guitar_ritual_web/live/exercise_editor_live_test.exs # "usado em 3 blocos" / "usado em 1 bloco" / no mention at 0; from=plan back and save → /plan
mix test test/guitar_ritual_web/plans_logging_test.exs     # SENTINEL notes never logged
mix test test/guitar_ritual/production_build_test.exs      # /__test__/plans/* absent in prod
mix test test/guitar_ritual_web/catalog_coverage_test.exs  # every plan.* key has pt-BR text and plurals
```

## 3. Client checks (Vitest)

```bash
npm --prefix assets test -- plan     # model.test.ts, sync.test.ts, board.test.ts
npm --prefix assets test -- leave_guard exercise_editor
```

Expected: model — every op, availability matrix (Monday/Sunday/first/last/only/full day), totals
and formatting ("45 min", "1 h", "4 h 5 min"), 240 not highlighted / 245 highlighted, today with
`UTC−3` at 2026-12-08T01:00Z → Monday and invalid zone → America/Sao_Paulo; sync — strict order,
one in flight, backoff sequence capped at 30 s, timeout → unsaved, reconnect rebase + resend,
`invalid`/`full`/`gone` terminal; board — ids/ARIA from the UI contract, XSS-shaped name renders as
text.

## 4. End-to-end checks (Playwright, `MIX_ENV=e2e`)

```bash
npm --prefix e2e test -- plan-
```

| Spec | Proves |
|---|---|
| `plan-create.spec.ts` | US1: empty state → create (double click) → 7 rest days, today selected; add exercise twice to Wednesday → two blocks at end, totals, 6 rest days; SC-001 under 1 min |
| `plan-today.spec.ts` | FR-002: `timezoneId: "America/Sao_Paulo"` + clock 2026-12-08T01:00Z → Monday marked |
| `plan-block.spec.ts` | US2: edit duration/tempos/notes/metronome, refused values keep previous, reload persists, library exercise unchanged |
| `plan-reorder.spec.ts` | US3: up/down/prev/next day, duplicate below + selected, remove → focus on day; unavailable buttons announced |
| `plan-resilience.spec.ts` | US4: `context.setOffline(true)` → edit, two quick changes → unsaved markers + status; back online → saved once each (DB count), markers clear; fault route → retry with backoff |
| `plan-leave.spec.ts` | US4-3: unsaved → menu link shows dialog; reload/close → `beforeunload`; browser back → `beforeunload`; clean → no prompt |
| `plan-limits.spec.ts` | seeded 245-min day highlighted with icon + text, 240 not; seeded 30-block day refuses add/duplicate, move into it unavailable |
| `plan-practice-delete.spec.ts` | US5: Practice today → `/practice` on a rest day; exercise in 3 blocks → dialog "usado em 3 blocos" → blocks gone; cancel keeps them |
| `plan-library.spec.ts` | search/filter same as Exercises screen, no-match + clear, empty invitation, shortcut → New exercise → back to Plan |
| `plan-a11y.spec.ts` | axe zero violations on every state in ui-plan-screen § 7 at 320 and 1280 px; keyboard-only build of a plan (SC-006); reduced motion |

## 5. Manual smoke (optional)

```bash
docker compose up -d --wait db && mix phx.server
```

Sign in through the simulated Google consent at `http://localhost:4000`, open **Plano**, create the
plan, add blocks, then stop the database (`docker compose stop db`), edit a block and confirm the
"Não salvo" marker; `docker compose start db` and watch the marker clear within 30 s.
