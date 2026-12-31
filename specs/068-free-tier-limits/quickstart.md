# Quickstart: validating Free limits (068)

## Prerequisites

- Toolchain from `mise.toml` (`mise install`), PostgreSQL 18 via `docker compose up --wait db`.
- `mix setup` done; `npm --prefix e2e ci` for browser tests.
- No account is on Free outside tests (PR-6): every scenario below places a test account on Free
  with `POST /__test__/tier` ([contracts/device-and-test-support.md](./contracts/device-and-test-support.md))
  or the ExUnit `set_tier` helper.

## Manual walk (dev server, `mix phx.server`, test-support routes enabled)

1. Sign in with the fake Google provider; seed 30 exercises; set the tier to Free.
2. `/exercises/new`: type a name and notes, Save → limit notice states 30, says to delete 1, "Pro
   raises this limit"; typed text still there. Delete one exercise in another tab; Save again → saved.
3. Seed 12 plans (3 active) and 40 exercises while Pro; set Free. `/plans`: 3 plans without Tag,
   9 with "Read-only"; exactly one plan shown active (the first in practice order). Open a read-only
   plan: rename and block editing absent, Practice/Activate/Delete present.
4. Set Pro again: the 3 plans are active again, no Tag anywhere ([data-model.md](./data-model.md),
   effective active plans).
5. Copy a gallery plan on Free with 2 plans and 30 own exercises: copy succeeds, own count still 30,
   every clip and tablature present; adding a clip on a copied exercise above 3 is refused.
6. `/progress` with 10 seeded weeks on Free: current and 3 previous weeks open; the next "previous"
   shows the history notice and no numbers; `/progress?week=<10 weeks ago>` the same.
7. `/practice` on Free with one kept take on the exercise: Record shows the kept-takes notice before
   recording; delete the take → Record works.

## Automated checks

| Area | Command | Covers |
|---|---|---|
| Entitlements growth rule, single source | `mix test test/fretmonk/entitlements_test.exs test/fretmonk/entitlements_single_source_test.exs` | FR-004, SC-010 |
| Own exercise count, concurrency, routes | `mix test test/fretmonk/exercises_free_limits_test.exs` (new) | FR-001, FR-007, FR-008, FR-021, SC-001 |
| Growth rule on clips / tablatures / audio | `mix test test/fretmonk/exercises/exercise_test.exs` | FR-014, US 4 |
| Read-only set, ties, deletion follow-up, non-changes | `mix test test/fretmonk/free_read_only_test.exs` (new) | FR-009–FR-012, SC-005 |
| Effective activation, return to Pro | `mix test test/fretmonk/plans_test.exs` | FR-013, FR-016, SC-004, SC-006 |
| Copy complete on Free | `mix test test/fretmonk/plans/copy_ready_plan_test.exs test/fretmonk/plans/concurrency_test.exs` | FR-007, FR-008, SC-007 |
| History floor | `mix test test/fretmonk/progress_test.exs test/fretmonk_web/live/progress_live_test.exs` | FR-003, SC-009 |
| Messages, both locales, no price | `mix test test/fretmonk_web/components/limit_components_test.exs` (new) | FR-005, FR-020, SC-002 |
| LiveViews: form kept, notices, Tags, Pro unchanged | `mix test test/fretmonk_web/live/exercise_editor_live_test.exs test/fretmonk_web/live/plans_live_test.exs test/fretmonk_web/live/plan_live_test.exs` | FR-006, FR-011, FR-019, SC-003, SC-011 |
| Export unchanged | `mix test test/fretmonk/data_export_test.exs` | FR-018 |
| Recorder kept-takes rule | `npm --prefix assets test -- recorder` | FR-015, FR-017 |
| Browser: exercises | `npm --prefix e2e run test:only -- exercises-free-limits` | US 1, US 4 |
| Browser: plans, copy, read-only, return to Pro | `npm --prefix e2e run test:only -- plans-free-` | US 1–3, US 6 |
| Browser: progress | `npm --prefix e2e run test:only -- progress-free-history` | US 5 |
| Browser: takes, mid-session change | `npm --prefix e2e run test:only -- practice-free-takes` | US 4, US 6 |
| Groups | `npm --prefix e2e run check:groups -- --union` | each new spec in exactly one group |
| Final gate | `scripts/check.sh fast` plus the `test:only` rows above | |

The full browser suite is not run in the session; CI runs it when the `e2e` label is added.

## Expected outcomes

- Every refusal: number stated, what to do now, "Pro raises this limit", no price, focus moved.
- After Pro → Free → Pro with no activation change on Free: identical data, same active plans.
- On Pro: no Tag, no notice, no new disabled control.
