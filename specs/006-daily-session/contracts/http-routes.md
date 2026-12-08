# Contract: HTTP routes (changes in 006)

| Method | Path | Pipeline / session | Handler | Notes |
|---|---|---|---|---|
| `GET` (live) | `/practice` | `:browser`, `:require_authenticated`, `live_session :frame` (unchanged) | `PracticeLive` | placeholder replaced by the session screen; signed-out → sign-in (002 behaviour) |
| `POST` | `/practice/facts` | new `:practice_json` (json, session, CSRF, scope) | `PracticeFactController.create` | [practice-protocol.md § 2](./practice-protocol.md); `401` JSON when signed out, never a redirect |
| `POST` | `/__test__/practice/fail-next-fact` | test routes only | `TestSupportController.fail_next_practice_fact` | `204` |
| `GET` | `/__test__/practice/sessions` | test routes only, browser session | `TestSupportController.practice_sessions` | JSON list |
| `POST` | `/__test__/plans/seed` | test routes only | `TestSupportController.seed_plan` (extended) | optional `instructions`, `notes`, `tools` per group |

Unchanged: `/plan` (its "Praticar hoje" link already navigates to `/practice`), the frame
destination "Praticar" (`navigation.ex`), the service worker (navigations only; it does not cache
the practice screen — opening offline is out of scope, EC-5.4).

`production_build_test.exs` asserts that `/__test__/practice/*` routes do not exist in `prod`.
