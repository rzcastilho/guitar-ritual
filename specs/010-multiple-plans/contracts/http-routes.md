# Contract: HTTP routes delta

Extends `specs/005-weekly-plan/contracts/http-routes.md` and
`specs/006-daily-session/contracts/http-routes.md`.

## Product routes

| Method | Path | Pipeline / live session | Change |
|---|---|---|---|
| GET | `/plan` | `:browser` + auth, `live_session :plan` | now `PlanLive :index` (default selection) |
| GET | `/plan/:id` | same | **new**, `PlanLive :show` |
| GET | `/practice` | `live_session :frame` | unchanged route; new `:no_active` state |
| POST | `/practice/facts` | unchanged | `plan_id` accepted for any own plan (FR-012b) |

## Test-only routes (`test_routes` builds: `test`, `e2e`)

| Method | Path | Change |
|---|---|---|
| POST | `/__test__/plans/seed` | gains optional `name` (string) and `active` (boolean, default: true when the user has no active plan) so a spec can seed several plans; returns `{"plan_id": "…"}`. Replaces the 005 call to `Plans.create_plan/1` with `create_plan/3`. |
| POST | `/__test__/plans/seed-many` | **new**: `{"count": n, "prefix": "Plan"}` (1 ≤ n ≤ 100) creates `n` empty plans for the signed-in user (performance and limit specs) |

Both test routes reject requests without a signed-in session, exactly like the existing seed.
