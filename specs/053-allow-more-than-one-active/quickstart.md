# Quickstart: validating "Allow more than one active plan"

Run guide for [plan.md](./plan.md). Contracts: [plans-activation](./contracts/plans-activation.md),
[practice-protocol](./contracts/practice-protocol.md), [ui-text](./contracts/ui-text.md). Data:
[data-model.md](./data-model.md).

## Prerequisites

```bash
mise install                       # Elixir 1.20 / OTP 28, Node 24 from mise.toml
docker compose up -d --wait db     # PostgreSQL 18, healthy when pg_isready answers
mix setup                          # deps, ecto.create, ecto.migrate (runs the new migration)
npm --prefix assets ci && npm --prefix e2e ci
```

Check the migration applied:

```bash
docker compose exec db psql -U postgres -d fretmonk_dev -c "\d plans" | grep plans_user_id_active_index
# expect: btree (user_id) WHERE active   (no UNIQUE)
docker compose exec db psql -U postgres -d fretmonk_dev -c "\d practice_sessions" | grep -E "BETWEEN"
# expect: block_count BETWEEN 1 AND 90, minutes BETWEEN 5 AND 10800
```

(The database name follows `config/dev.exs`; adjust if it differs.)

## Manual scenarios (dev server, `mix phx.server`)

1. **Two active plans, one session** (US1): create "Technique" and "Repertoire", add blocks on
   today's weekday to both, activate both on `/plans`. Both rows show the "Active" tag.
   Open `/practice`: two groups headed "Repertoire" then "Technique"; reload mid-way, progress stays;
   complete the session → `/progress` session count +1.
2. **Limit** (US2): activate a third plan, then a fourth → error notice "You can have up to 3 active
   plans. Deactivate one to activate this plan."; deactivate one, activate the fourth → works.
3. **Rest days** (US3): plan A has no Wednesday blocks, plan B has 3 → Wednesday shows 3 in the day
   picker; deactivate B → Wednesday is a rest day.
4. **Deactivate/reactivate keeps progress** (US4): practice part of plan A, deactivate A, practice B
   and let the state save, reactivate A, reopen Practice → A's progress is back.
5. **Text** (US5): switch the account language between PT and EN; check the `/plan` header, delete
   confirmation and gallery copy dialog with 0, 1 and 2 active plans; export data with 2 active
   plans → exactly 2 `"active": true`.

## Automated checks

| What | Command | Expected |
|---|---|---|
| Plans context: activation, limit, concurrency (3 under parallel requests), idempotency, deactivate, delete, default plan, order | `mix test test/fretmonk/plans_test.exs test/fretmonk/plans/concurrency_test.exs test/fretmonk/plans/management_test.exs test/fretmonk/plans/constraints_test.exs` | pass |
| Migration up/down guards | `mix test test/fretmonk/plans/migration_test.exs test/fretmonk/migrations_test.exs` | pass |
| Practice: combined session, day counts, rest day, per-block merge, 90/10,800 limits, plan link | `mix test test/fretmonk/practice_test.exs test/fretmonk/practice/constraints_test.exs test/fretmonk_web/controllers/practice_fact_controller_test.exs` | pass |
| Progress targets and session count | `mix test test/fretmonk/progress_test.exs` | pass |
| Export | `mix test test/fretmonk/data_export_test.exs` | pass |
| Screens | `mix test test/fretmonk_web/live/plans_live_test.exs test/fretmonk_web/live/plan_live_test.exs test/fretmonk_web/live/practice_live_test.exs test/fretmonk_web/live/gallery_plan_live_test.exs` | pass |
| Practice engine (grouping, restore overlay, plan_id on facts, keys) | `npm --prefix assets test -- practice_engine practice_session` | pass |
| Browser: activation, limit, two tabs | `npm --prefix e2e run test:only -- plans-multi-active plans-two-tabs` | pass |
| Browser: combined session, 3 × 30, deactivate/reactivate | `npm --prefix e2e run test:only -- practice-multi-plan practice-plan-change` | pass |
| Browser: header, delete, copy dialog, export | `npm --prefix e2e run test:only -- plan-today plans-delete gallery-copy-flow gallery-community-copy data-export` | pass |
| Group sizes | `npm --prefix e2e run check:groups -- --union` | pass, no group over 400 |
| Precommit | `mix precommit` | clean |
| Final local gate (once; everything except the browser suite) | `scripts/check.sh fast` | pass |
| Full browser suite | left to CI (operator decision); not run locally | CI green |
