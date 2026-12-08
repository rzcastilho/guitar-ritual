# Contract: Routes

All routes below require sign-in (`:require_authenticated` pipeline + `on_mount`); signed-out
visitors are redirected to sign in (002 behaviour).

| Method | Path | Handler | Change |
|---|---|---|---|
| live | `/plan` | `GuitarRitualWeb.PlanLive` | **moved** from `live_session :frame` to new `live_session :plan` (same `on_mount`: `UserAuth :require_authenticated`, `FrameHooks`) so that entering/leaving is a document navigation (R-13); placeholder replaced |
| live | `/exercises/new?from=plan` | `ExerciseEditorLive :new` | **new param** `from` (only `plan` recognised): back/cancel → `/plan`, successful save → `/plan` (R-14) |
| live | `/exercises/:id` | `ExerciseEditorLive :edit` | delete dialog shows "used in N blocks" (R-11) |
| live | `/practice` | `PracticeLive` | unchanged; target of "Practice today" |

`PlanLive` events (not HTTP): `create_plan`, `library_filter` (phx-change, `q`, `category`),
`clear_filters`, and the hook events in [plan-sync-protocol.md](./plan-sync-protocol.md).

## Test-only routes (compiled only with `:test_routes`, absent from prod — asserted in `production_build_test.exs`)

| Method | Path | Effect |
|---|---|---|
| POST | `/__test__/plans/fail-next-change` | Next `Plans.apply_change/2` raises `DBConnection.ConnectionError` once → `retry` |
| POST | `/__test__/plans/seed` | Creates the signed-in user's plan with given blocks (e2e setup, e.g. 30 blocks on a day, 245 min day) |
