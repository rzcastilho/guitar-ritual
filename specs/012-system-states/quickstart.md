# Quickstart: Loading, Saving and Offline States

**Feature**: `012-system-states` | **Plan**: [plan.md](./plan.md) | Contracts:
[ui-states](./contracts/ui-states.md), [live-events](./contracts/live-events.md),
[client-modules](./contracts/client-modules.md) | Data: [data-model.md](./data-model.md)

This is a validation guide: how to prove the feature works end to end. It contains no
implementation.

## Prerequisites

```bash
mise install                    # Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 (mise.toml)
docker compose up -d --wait db  # PostgreSQL 18 on localhost:5432; returns once pg_isready passes
mix setup                       # deps, ecto.create + migrate (no new migration in this feature), assets
npm --prefix assets ci && npm --prefix e2e ci   # @playwright/test pinned to 1.65.2
```

No schema change: `docker compose exec db psql -U postgres guitar_ritual_dev -c '\dt'` lists the
same tables as before the feature.

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover
```

Expected: exit code 0.

## 2. Server checks (ExUnit)

```bash
mix test test/guitar_ritual_web/live/exercises_live_test.exs \
         test/guitar_ritual_web/live/exercise_editor_live_test.exs \
         test/guitar_ritual_web/live/plan_live_test.exs \
         test/guitar_ritual_web/live/practice_live_test.exs \
         test/guitar_ritual_web/state_components_test.exs \
         test/guitar_ritual_web/shell_components_test.exs \
         test/guitar_ritual_web/stylesheet_tokens_test.exs \
         test/guitar_ritual_web/catalog_test.exs test/guitar_ritual_web/catalog_coverage_test.exs
```

Expected outcomes:

- Exercise list: with `fail_next!({:load, "exercises"})` armed, a filter change renders
  `#exercises-load-failed` with `#exercises-load-retry` inside the frame (no crash, no 500);
  `retry_load` renders the rows again; both push `exercises:loaded` (`assert_push_event`).
- Editor: a successful save pushes `exercise:save_result` `saved`; with `fail_next_save!` it pushes
  `failed` and the form values are unchanged; validation errors push `invalid`.
- Plan: the `load` event with the plan load seam armed replies `%{status: "retry"}`.
- Layout: `#offline-banner` is rendered right after `#top-bar` on frame and public pages with
  `data-offline-context` `plan` on `/plan`, `practice` on `/practice`, `general` elsewhere; the
  root layout has no `#offline-indicator`.
- Stylesheet: `dashed` appears only in the pending rule; the spinner animation is inside
  `prefers-reduced-motion: no-preference`.
- Catalogs: every new key exists in pt-BR and en (client and Gettext); obsolete keys are gone.

## 3. Client checks (Vitest)

```bash
npm --prefix assets run typecheck
npm --prefix assets test -- save_indicator load_state connection plan_sync plan_board \
  practice_outbox practice_engine practice_tempo_log exercise_editor exercise_list clip_model clip_view theme
```

Expected outcomes (fake timers):

- `SaveIndicator`: "Saved" visible at 2999 ms, gone at 3000 ms; a new `saving()` inside the 3 s
  then `saved()` restarts the timer; "Not saved" still present after 10 s; "Try again" calls
  `onRetry`; Not saved text node has `role="alert"`.
- `LoadState`: nothing at 299 ms, skeleton at 300 ms, success at 200 ms never shows it; 10 s →
  failure block; a late reply of an older attempt is ignored; region `aria-busy` + label; shapes
  `aria-hidden`.
- `connection`: offline event → banner visible with context text; tag hidden at 0, "1 entry …" /
  "2 entries …" (both locales); online → hidden; socket error while online → not shown.
- `SyncQueue`: `onActivity` sequence `sending → idle` on ok; `failed` on timeout/`retry`;
  `retryNow()` skips the back-off; send order and back-off values unchanged (existing tests pass).
- Plan board: failure online → indicator Not saved and block keeps the typed value with
  `data-pending`; offline failure → no Not saved, pending form only; Try again → Saving → Saved.
- Outbox: `sending`/`outcome` events emitted in order; existing outbox tests unchanged.
- Engine: offline tempo log → token `data-pending` + "not saved yet"; online `retry` → tempo
  indicator Not saved; confirmation → pending form removed, Saved.
- `failureOf`: 100 → removed, 101/150 → embedding, 2/5 → load, any code offline → offline.

## 4. Browser checks (Playwright, `MIX_ENV=e2e`)

```bash
npm --prefix e2e test -- tests/system-states-save.spec.ts tests/system-states-offline.spec.ts \
  tests/system-states-load.spec.ts tests/offline.spec.ts tests/practice-tempo-offline.spec.ts \
  tests/plan-resilience.spec.ts tests/exercises-resilience.spec.ts tests/practice-clips-failures.spec.ts \
  tests/a11y.spec.ts tests/motion.spec.ts tests/layout.spec.ts
```

(`e2e/playwright.config.ts` starts the app with `scripts/e2e/start_prod.sh`, test routes on, as for
every earlier slice.)

| Spec scenario | Test | Setup → expected |
|---|---|---|
| US1-1, US1-5 | `system-states-save.spec.ts` | edit a plan block → `#plan-save-indicator [data-state=saving]` then `saved`, gone 3 s later (`page.clock`) |
| US1-2, US1-3, US1-4, SC-001 | same | `fail-next-change` ×N, edit notes → block keeps text, `data-pending`, Not saved + `#plan-save-retry`; still there after 3 s; Try again → Saved |
| US1-6 | same | editor, `context.setOffline(true)`, Save → every field as typed, `#exercise-save-indicator` Not saved; online + Try again → Saved |
| US1-1 (editor/tempo), SC-001 | same | `fail-next-save` / `fail-next-fact` → Not saved + Try again on `#exercise-save-indicator` / `#tempo-log-save-indicator` |
| US1-7 | same | offline plan edit → pending form + tag "1 entry waiting to sync", no Not saved; online → Saving… → Saved, form and tag cleared |
| US2-1, US2-5, US2-6, SC-004 | `system-states-offline.spec.ts` | `setOffline(true)` on session / plan / exercises → `#offline-banner` visible < 1 s below `#top-bar` with the context text; online → hidden < 1 s without action |
| US2-2, US2-3, US2-7, SC-005 | same + `practice-tempo-offline.spec.ts` | offline log clean tempo → token dashed + "not saved yet", tag "1 entry…"; complete a block → "2 entries…"; online → all cleared, server has exactly one entry per fact |
| US2-4 | same | online with zero pending → tag hidden |
| Edge: reload offline | same | queue a tempo offline, reload offline (service worker page) then online page load with stored facts → token still pending until sync |
| US3-1, US3-2, SC-002 | `system-states-load.spec.ts` | `delay-next` 1000 ms on exercises filter → `#exercises-region[aria-busy=true]` + skeleton by 300 ms + one frame; `delay-next` 100 ms → skeleton never attached |
| US3-3, US3-4, SC-003 | same | `fail-next` on exercises / plan / practice → failure title, text, Try again; Try again → content |
| US3-5 | same | `delay-next` 15000 ms + `page.clock` 10 s → failure state |
| US3-6 | same | first visit of `/exercises` → no skeleton ever attached |
| US4-1 – US4-4 | `practice-clips-failures.spec.ts` (fake IFrame API, codes 100/150/5 and offline) | 16:9 box kept, title, matching reason, retry only for load, link href = clip watch URL |
| SC-006, FR-014 | `a11y.spec.ts`, `layout.spec.ts`, `motion.spec.ts` | axe zero violations on every state in dark and light; 320 and 1920 in pt-BR without horizontal scroll; reduced motion → spinner not animated |

## 5. Manual pre-merge checks (for `### Pre-merge manual verification` in tasks.md)

Not automatable; performed by the operator before merging, results recorded in the PR description:

- Visual review of every state against the "States" board in dark and light (skeleton proportions,
  banner neutrality, dashed pending form, indicator alignment in the plan header line).
- SC-007 comprehension check: show a first-time user the plan's "Not saved" state and confirm they
  can say, within 10 seconds, that their work is still on screen and how to retry.
- Real YouTube check: a removed video and an embedding-disabled video show the matching reason and
  the "Open on YouTube" link opens the clip at its start.
