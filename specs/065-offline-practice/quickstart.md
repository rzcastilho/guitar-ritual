# Quickstart: validate offline practice start (065)

Contracts: [http-practice-week](contracts/http-practice-week.md),
[http-sign-out-owed](contracts/http-sign-out-owed.md),
[service-worker-offline](contracts/service-worker-offline.md),
[ui-offline-practice](contracts/ui-offline-practice.md). Data: [data-model.md](data-model.md).

## Prerequisites

```bash
mise install                      # Erlang, Elixir, Node from mise.toml
docker compose up --wait db       # PostgreSQL 18, healthy when pg_isready answers
mix setup                         # deps, database, assets
npm --prefix e2e ci               # @playwright/test pinned to the image (1.65.2)
```

Run the server with the local fake Google provider (no real credentials; `GOOGLE_CLIENT_ID` /
`GOOGLE_CLIENT_SECRET` unset in dev and test): `mix phx.server`, then sign in at
`http://localhost:4000/sign-in` with the simulated provider.

## Manual scenarios (developer walkthrough)

1. **Offline start (US1).** Signed in, open `/practice` with a plan that has blocks today; wait for the
   page. In DevTools → Application, `guitar-ritual` → `kept_weeks` has one record with 7 days. Set the
   Network panel to Offline, close the tab, open `/practice` again → today's blocks, `#practice-plan-from`
   "Plan from <weekday>, <time>", timer starts, metronome runs; video area shows the media notice.
2. **Slow server (US1 AS6).** Online, throttle so `/practice` takes over 5 s → the kept plan opens at 5 s.
3. **Pending and sync (US2).** Offline, complete a block and log a tempo → "not saved yet" and the
   waiting tag count 2. Reload offline → still there. Go online → marks clear; `/progress` shows them
   once on the practiced day.
4. **Plan changed elsewhere (US3).** In a second browser profile edit today's block; practice offline
   in the first; reconnect with no block running → facts accepted, screen shows the new plan, line gone.
5. **Sign-out (US4).** With pending facts, open the account menu, press Sign out → in-place warning
   with the count; Stay signed in → unchanged; Sign out anyway → `kept_weeks`, `outbox` of the account
   and `fretmonk-owner` gone, recorder takes still there. Offline sign-out, then online `/practice` →
   sign-in screen.
6. **Other screens (US5).** Offline with a kept week, open `/plan` → offline notice with "Back to
   today's practice"; after sign-out → notice without it.

## Automated checks

| Check | Command | Expected |
|---|---|---|
| Server: week endpoint, owed sign-out, fact idempotency per kind | `mix test test/fretmonk/practice_week_test.exs test/fretmonk_web/controllers/practice_week_controller_test.exs test/fretmonk_web/controllers/session_controller_owed_test.exs test/fretmonk/practice_fact_idempotency_test.exs` | all pass |
| Client: kept week, host, shell boot, sign-out guard, formatter, worker routing | `npm --prefix assets test -- kept_week host offline_shell sign_out_guard format sw_route` | all pass |
| Offline start, 5 s fallback and offline `@timing` metronome probe | `npm --prefix e2e run test:only -- practice-offline-start` | pass |
| Pending facts and sync once | `npm --prefix e2e run test:only -- practice-offline-sync` | pass |
| Plan changed on another device | `npm --prefix e2e run test:only -- practice-offline-plan-change` | pass |
| Sign-out warning, offline sign-out, second account | `npm --prefix e2e run test:only -- account-sign-out-offline` | pass |
| Offline notice link back to practice | `npm --prefix e2e run test:only -- offline-notice-back-to-practice` | pass |
| Delivered offline specs still pass | `npm --prefix e2e run test:only -- practice-offline practice-tempo-offline system-states-offline offline account-install-app` | pass |
| Layout of the new offline states (320/1440, 44 px, container alignment) | `npm --prefix e2e run test:only -- practice-offline-layout` | pass |
| Delivered specs affected by the engine refactor, the `/offline` shell and the account menu | `npm --prefix e2e run test:only -- practice-metronome-timing practice-summary practice-streak-summary account-menu a11y brand shell landing-isolation audit-045-layout i18n-pseudo-layout design-conformance-layout` | pass |
| Conformance audit of the changed screens | `npm --prefix e2e run test:only -- conformance-audit` | pass |
| Groups still balanced | `npm --prefix e2e run check:groups -- --union` | pass |
| Final gate | `scripts/check.sh fast` | pass |

The full browser suite is not run here; CI runs it on the pull request with the `e2e` label.

## Pre-merge manual verification (operator)

- Mid-range phone, airplane mode: today's blocks visible and timer startable within 3 s (FR-029,
  SC-001); record the time in the PR.
- Same phone, 30-minute offline session: metronome within 5 ms per click by the documented 064/052
  measurement procedure (SC-002).
- Compare `/practice` (kept-plan mode), `/offline` and the account menu warning with their pictures at
  1440 px and check at 320 px, both themes (Principle VIII).
