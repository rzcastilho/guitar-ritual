# Quickstart: Practice week streak (062)

Validation guide. Details live in [data-model.md](./data-model.md) and [contracts/](./contracts/).

## Prerequisites

- Toolchain from `mise.toml` (Elixir 1.20 / OTP 28, Node 24); `mise install` already done.
- Database: `docker compose up --wait db` (PostgreSQL 18 on localhost:5432).
- `mix setup` (deps, `ecto.setup`, assets) and `npm --prefix e2e ci` for browser tests.

## Automated checks

| What | Command | Expected |
|---|---|---|
| Streak rules (pure, ≥ 12 histories) | `mix test test/fretmonk/progress/streak_test.exs` | all pass |
| Streak query (zone, tier, deleted plan, tempo-only) | `mix test test/fretmonk/progress/streak_query_test.exs` | all pass |
| Five years of daily sessions | `mix test test/fretmonk/progress/performance_test.exs` | streak within budget |
| Progress block states, navigation, failure | `mix test test/fretmonk_web/live/progress_live_test.exs` | all pass |
| `load` streak field and `streak` event | `mix test test/fretmonk_web/live/practice_live_test.exs` | all pass |
| Catalog tone scan (server) | `mix test test/fretmonk_web/streak_copy_test.exs` | no banned word |
| Client projection, render, store, tone scan | `npm --prefix assets test -- streak` | all pass |
| Progress streak in the browser | `npm --prefix e2e run test:only -- progress-streak` | all pass |
| Summary streak in the browser (online and offline) | `npm --prefix e2e run test:only -- practice-streak-summary` | all pass |
| Existing progress and summary specs still pass | `npm --prefix e2e run test:only -- progress practice-summary` | all pass |
| Runtime conformance audit of `/progress` and `/practice` | `npm --prefix e2e run test:only -- design-conformance-layout` | all pass |
| Groups still consistent | `npm --prefix e2e run check:groups -- --union` | no group over 400 |
| Final gate | `scripts/check.sh fast` | green |

The full browser suite is not run in a session; CI runs it on the pull request (`e2e` label).

## Manual scenarios (dev server: `mix phx.server`, sign in with the local fake provider)

Seed completed sessions with the test route (test builds) or by finishing sessions on several pinned
days.

1. **Running streak, not yet this week** (US2-1): sessions on one day of each of the last 4 weeks,
   none this week, open `/progress` on a Wednesday → `#progress-streak[data-state=pending]`, current
   "4 weeks", keep note, no zero.
2. **Session finishes the streak** (US1-1, SC-001): from 1, finish a session on `/practice` → summary
   shows "5 weeks in a row" and today marked; `/progress` then shows 5, no note.
3. **Ended streak** (US2-3, US3-3): last session two weeks ago → no number for current; statement
   "Your last streak was N weeks. A session this week starts a new one."; longest still shown.
4. **Never practiced** (US2-4): fresh account → `#progress-streak-invite` only; no days list.
5. **Week controls** (US2-6): press previous week → `#progress-streak` unchanged, stats change.
6. **Offline summary** (US1-4/5): DevTools offline after the practice screen loaded, finish the last
   block → figures counted, no error; fresh browser profile offline → `#practice-summary-streak-saved`.
7. **Free tier, long history** (US2-7, SC-008): Free account with a 12-week run older than 4 weeks →
   longest 12.
8. **Both languages, 320 and 1440 points, both themes**: plurals correct, no horizontal overflow,
   screen reader reads current, longest, then each day's state in order.
