# Quickstart: validating the Day's practice session (006-daily-session)

A run guide proving the feature works end to end. Contracts:
[practice-context.md](./contracts/practice-context.md),
[practice-protocol.md](./contracts/practice-protocol.md),
[http-routes.md](./contracts/http-routes.md), [ui-practice-screen.md](./contracts/ui-practice-screen.md).
Data: [data-model.md](./data-model.md). Decisions: [research.md](./research.md).

## Prerequisites

- Toolchains from `mise.toml` (`mise install`): Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0.
- Database: `docker compose up -d --wait db` (PostgreSQL 18 on `localhost:5432`; returns once
  `pg_isready` passes). Inspect with
  `docker compose exec db psql -U postgres guitar_ritual_dev -c 'select date, weekday, minutes, block_count from practice_sessions'`.
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci` (Playwright 1.65.2
  browsers come from the image). No new packages (R-20).
- Migrate: `mix ecto.migrate` (creates `practice_day_states`, `practice_sessions`).

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover
```

Expected: every step exits 0.

## 2. Server checks (ExUnit)

```bash
mix test test/guitar_ritual/practice_test.exs                # open/open_day shapes; rest day + last chosen weekday; date window; LWW day_state; counted logic: two tabs → 1 record, same fact twice → 1 record, re-completion 60 → +5 (2 records, 65 min), added block → new record; record date = fact date (midnight); plan change merge inputs (day_blocks current data)
mix test test/guitar_ritual/practice/constraints_test.exs    # CHECKs and unique (user, date, weekday) reject bad direct inserts
mix test test/guitar_ritual/practice/ownership_test.exs      # foreign plan_id stored NULL; user A never reads/changes B's states or sessions
mix test test/guitar_ritual/practice/workers/prune_day_states_test.exs  # date < today−3 deleted, sessions untouched
mix test test/guitar_ritual/plans_test.exs                   # day_blocks order/current values, day_counts
mix test test/guitar_ritual_web/controllers/practice_fact_controller_test.exs  # 200 ok/duplicate, 422 per field, 401 signed out (no redirect), 403 bad CSRF, 503 via fail-next-fact
mix test test/guitar_ritual_web/live/practice_live_test.exs  # #practice-no-plan + link; #practice-engine hook attrs; load/load_day replies via render_hook + assert_reply
mix test test/guitar_ritual_web/practice_logging_test.exs    # SENTINEL instructions/notes never logged on load or facts
mix test test/guitar_ritual/production_build_test.exs        # /__test__/practice/* absent in prod
mix test test/guitar_ritual_web/catalog_coverage_test.exs    # every practice.* key has pt-BR text and plurals
```

## 3. Client checks (Vitest)

```bash
npm --prefix assets test -- time_zone        # date+weekday in UTC−3 at 2026-12-09T01:30Z → 2026-12-08 Tue; bad zone → São Paulo
npm --prefix assets test -- practice_timer   # countdown from duration; pause keeps time; 10 min with 3 min hidden → |shown − real| ≤ 1 s; crash restore ≤ real remaining
npm --prefix assets test -- practice_session # initial focus; nextPending wraps; states as text; progress; restart lowers; merge add/remove/cap; pendingCompletion counts only uncounted blocks
npm --prefix assets test -- practice_outbox  # in-order single flight; coalesce day_state; 5xx backoff 1→30 s; 401 holds; 422 drops; other owner never sent; resend after timeout never duplicates
npm --prefix assets test -- practice_chime   # scheduled at deadline on audio clock; cancelled on pause/select/complete; blocked → data-sound=blocked, message still shown
npm --prefix assets test -- practice_engine  # DOM: ids of ui-practice-screen.md, aria-pressed, announcements, zero message re-shown without sound
npm --prefix assets run typecheck
```

## 4. Browser checks (Playwright, `MIX_ENV=e2e`)

```bash
npm --prefix e2e test -- practice-today        # US1: seed today 10/15/5 min, start/pause, complete 1, skip 2 via 3, return to 2 → summary 3 blocos · 30 min; /__test__/practice/sessions → exactly 1 record today
npm --prefix e2e test -- practice-timer        # page.clock: run 3 min hidden (visibilitychange) → shown time reduced by 3 min; 10-min run drift ≤ 1 s; zero → #practice-zero + alert, data-sound
npm --prefix e2e test -- practice-leave        # US2-1/2: 1 completed + 4:00 left → reload → same; clock to next day → all pending
npm --prefix e2e test -- practice-midnight     # timezoneId America/Sao_Paulo, clock 23:50; offline/online at 00:05; complete at 00:10 → record date = previous day
npm --prefix e2e test -- practice-offline      # setOffline after load → timer works, completion shows "pendente", reload blocked by beforeunload; online → markers clear, 1 record; fail-next-fact → retried once, still 1 record
npm --prefix e2e test -- practice-plan-change  # add/remove blocks on /plan in a second page, reopen → added pending, removed gone, others keep state; duration cut caps remaining
npm --prefix e2e test -- practice-two-tabs     # same session in two pages, both complete last block → 1 record; reopen shows latest state
npm --prefix e2e test -- practice-rest         # empty today → picker; choose Wednesday → session; reload → Wednesday reopens + #practice-choose-day; all-empty plan → no choice + plan link; no plan → #practice-no-plan
npm --prefix e2e test -- practice-summary      # all completed on open → summary; restart a 5-min block and complete → second record {1, 5}; day totals 65 min
npm --prefix e2e test -- practice-tools        # no tool → message + #practice-tools-plan-link; metronome on → listed by name
npm --prefix e2e test -- practice-a11y         # axe in every view at 320 and 1280 px; keyboard-only US1; 44 px targets; reduced motion; XSS-shaped instructions/notes shown literally
npm --prefix e2e test -- practice-performance  # day with 30 blocks: #practice-start enabled < 2 s after navigation (SC-001)
```

## 5. Manual timing measurement (Principle III, recorded in `docs/operations/performance-log.md`)

1. `mix phx.server`, sign in on a phone and on a desktop browser; seed a 15-minute block for today.
2. Start the timer and a reference stopwatch at the same tap.
3. Desktop: switch to another tab for 5 min, return. Phone: lock the screen for 3 min, unlock.
4. At 10:00 elapsed on the stopwatch, read the timer: expected 5:00 ± 1 s (SC-003).
5. Let it reach 0:00 with the tab in the background: the chime is heard; on return, the zero
   message is visible. Repeat with the site's sound blocked in the browser settings: no chime, but
   the message still appears and is announced.
6. Log date, devices, browsers and measured difference.

## 6. Manual walkthrough (5 minutes)

1. Plan screen → "Praticar hoje" → session shows today's blocks; press Start (2 actions, SC-002).
2. Turn Wi-Fi off, complete a block: "Pendente de envio" appears and is announced; try closing the
   tab: the browser warns. Turn Wi-Fi on: "Tudo salvo".
3. Complete the rest: summary with blocks and minutes; check `practice_sessions` with `psql` (one row).
