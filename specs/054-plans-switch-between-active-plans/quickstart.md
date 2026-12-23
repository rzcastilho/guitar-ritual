# Quickstart: Switch Between Active Plans and Choose Their Order

Validation guide for [plan.md](./plan.md). Interfaces: [contracts/](./contracts/); data:
[data-model.md](./data-model.md).

## Prerequisites

```bash
mise install                      # Elixir 1.20 / OTP 28, Node 24 from mise.toml
docker compose up --wait db       # PostgreSQL 18, returns once pg_isready passes
mix setup                         # deps, ecto.create, ecto.migrate (includes add_plan_order)
npm --prefix e2e ci               # Playwright 1.65.2
```

## Manual scenarios (dev server: `mix phx.server`, sign in with the local fake provider)

1. **Switcher (US1)**: create plans "Alpha" and "Zeta", activate both on `/plans`. Open `/plan`:
   `#plan-switcher` lists Alpha then Zeta, Alpha marked "Current". Choose Zeta: URL is
   `/plan/<zeta-id>`; reload keeps Zeta; Back returns to Alpha.
2. **Unsaved changes (US1-5)**: on Alpha, change a block and, before it saves, choose Zeta in the
   switcher: `#plan-leave-dialog` opens. Stay keeps the edit on Alpha; Leave anyway opens Zeta
   with Zeta's own blocks.
3. **Inactive shown plan (US1-3)**: open an inactive plan by id: the switcher lists the active
   plans and none has `aria-current`. With only that plan's sibling active, the switcher still
   shows; deactivate all but the shown plan and the switcher is gone (US1-4).
4. **Move (US2)**: on `/plans`, press "Move up" on Zeta: list shows Zeta, Alpha; the announcer
   says "Zeta moved to position 1 of 2"; focus stays on Zeta's Move up, now `aria-disabled`.
   Reload: same order. Open Practice on a day both plans have blocks: the Zeta group comes first;
   `#practice-plan-order-link` points to `/plans`.
5. **Open session not re-sorted (US2-5)**: open Practice in tab A, move a plan in tab B; tab A keeps
   its groups; reopen Practice in tab A: new order, completed blocks still completed.
6. **Order validity (US4)**: order A, B, C; deactivate B → A, C; activate D → A, C, D; rename A →
   unchanged; delete C → A, D; reactivate B → A, D, B.
7. **Export (FR-019)**: download the data export: active plans carry `order_position` 1..3,
   inactive ones `null`.

## Automated checks

| Check | Command | Expected |
|---|---|---|
| Plan order context (moves, first move, idempotency, stale, invariant property test, activate/deactivate/rename/delete) | `mix test test/fretmonk/plans_test.exs test/fretmonk/plans` | pass |
| Progress tie-break by saved order | `mix test test/fretmonk/progress_test.exs` | pass |
| Export `order_position` | `mix test test/fretmonk/data_export_test.exs` | pass |
| Switcher, Move up/down, Practice link (LiveView) | `mix test test/fretmonk_web/live/plan_live_test.exs test/fretmonk_web/live/plans_live_test.exs test/fretmonk_web/live/practice_live_test.exs` | pass |
| Spec-to-group mapping | `npm --prefix e2e run check:groups -- --union` | every spec in one group; no group over 400 tests |
| Switcher in the browser (Back, reload, unsaved changes, keyboard, 320 points) | `npm --prefix e2e run test:only -- plan-switcher` | pass |
| Move up/down in the browser (focus, announcement, reload, two tabs) | `npm --prefix e2e run test:only -- plans-order` | pass |
| Practice groups follow the saved order | `npm --prefix e2e run test:only -- practice-plan-order` | pass |
| Existing specs touched by the change | `npm --prefix e2e run test:only -- plans-multi-active practice-multi-plan plan-leave plans-a11y plans-list` | pass |
| Conformance audit of `/plan` and `/plans` | `npm --prefix e2e run test:only -- gallery-conformance-audit` | pass |
| Fast gate | `scripts/check.sh fast` | pass |

The full browser suite is not run here; CI runs it when the `e2e` label is added to the pull
request.
