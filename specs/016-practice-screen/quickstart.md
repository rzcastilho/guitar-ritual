# Quickstart: validate the rebuilt Practice screen

This guide shows how to prove the feature works end to end. Related documents:

- Structure and ids: [contracts/ui-practice-screen.md](./contracts/ui-practice-screen.md).
- Interactions and the (unchanged) server events: [contracts/interactions.md](./contracts/interactions.md).
- Copy: [contracts/catalog-keys.md](./contracts/catalog-keys.md).
- View state and formats: [data-model.md](./data-model.md).
- Design decisions: [research.md](./research.md).

## 1. Prerequisites

- **Toolchain.** Install it from `mise.toml` (Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0) with `mise install`.
- **Database.** PostgreSQL 18 runs as the compose service `db` (`localhost:5432`). Start it with `docker compose up -d --wait db`, which returns once `pg_isready` passes. Use `docker compose exec db psql -U postgres guitar_ritual_dev` to inspect data, and run `pg_dump`/`pg_restore` the same way through `docker compose exec db`.
- **Dependencies.** Run `mix deps.get`, `npm --prefix assets ci` and `npm --prefix e2e ci`. `@playwright/test` is pinned to 1.65.2, the image's browser version.
- **No migration.** This feature changes no schema.

## 2. Run the app

```bash
mix ecto.setup            # first time
mix phx.server            # http://localhost:4000 → sign in with the simulated Google provider
```

Build a plan for today in `/plan` with:

- a "Técnica" block of 15 minutes with the Metrônomo chip, start 90 and target 120 bpm, notes and a clip,
- a block with no tools, and
- a block with only the metronome chip and no tempos.

Then open `/practice`. Playwright seeds the same data through `e2e/support/plans.ts` and
`e2e/support/practice.ts`.

## 3. Automated checks (the merge gate)

```bash
scripts/check.sh          # format, compile --warnings-as-errors, gettext, ExUnit, typecheck, Vitest, Playwright
mix precommit             # before finishing
```

Focused runs while iterating:

```bash
mix test test/guitar_ritual_web/live/practice_live_test.exs test/guitar_ritual_web/catalog_coverage_test.exs test/guitar_ritual_web/stylesheet_tokens_test.exs
npm --prefix assets test -- practice_ catalog clip_view
npm --prefix e2e test -- practice-
```

## 4. Scenario → check map

| Spec scenario | Expected outcome | Where it is verified |
|---|---|---|
| US1-1 timer card | `#practice-overline` "Técnica · 15 min" and `#practice-focus-heading`, `#practice-instructions`, `#practice-notes-well` (only with notes), `#practice-timer` "15:00", `#practice-start` | Vitest `practice_render.test.ts`; Playwright `practice-screen.spec.ts` |
| US1-2 start/pause, MM:SS | Start → "14:5x", the button becomes `#practice-pause`; pause keeps the time; `formatClock` gives "07:42", "120:00" | Vitest `practice_timer.test.ts`, `practice_engine.test.ts`; Playwright `practice-timer.spec.ts` |
| US1-3 / SC-005 no time announcements | `#practice-timer[aria-live=off]`; `#practice-status` text unchanged while the timer runs | Vitest; Playwright `practice-a11y.spec.ts` |
| US1-4 notice | At 00:00, `#practice-zero[role=status]` is inside `#practice-focus` below `.practice-transport` and starts with "Tempo esgotado."; its body text is set once; `#practice-alert` gets no time-up text; the chime fires (`data-sound`); the block is not completed | Vitest (fill-once, flag reset); Playwright `practice-timer.spec.ts` (fake clock) |
| US1-5 restart | Full duration and completed flag cleared | Vitest; Playwright |
| US1-6 prev/next | A running timer pauses with its time kept and the neighbor takes focus; at the ends the button is `aria-disabled="true"` and ignores clicks; no wrap | Vitest `practice_session.test.ts` (`adjacentBlock`), `practice_engine.test.ts`; Playwright `practice-screen.spec.ts` |
| US1-7 only uppercase | Of all elements in `#practice-engine`, only `#practice-overline` has computed `text-transform: uppercase`; no catalog value is all caps | Playwright; Vitest `catalog.test.ts` |
| US2-1/2 list items | One button per block; `.practice-block-meta` "Técnica · 15 min · Pendente"; a completed block shows a check in `.practice-block-number` and "Concluído" | Vitest; Playwright `practice-today.spec.ts`, `practice-plan-change.spec.ts` |
| US2-3 focus marking without shift | The focused item has `aria-pressed=true` and an accent border; the bounding boxes of the other items are identical before and after the focus change | Playwright |
| US2-4 progress | `#practice-progress` value/max/`aria-valuetext`; `#practice-progress-text` "{done} de {total} min" | Vitest; Playwright `practice-leave.spec.ts` |
| US2-5 select pauses | The previous block's remaining time is kept ("MM:SS restantes") | Vitest; Playwright `practice-leave.spec.ts` |
| US2-6 complete → next | "Concluído" plus a check, the next pending block after it (wrapping) is in focus, `document.activeElement` is `#practice-focus-heading` | Vitest; Playwright `practice-a11y.spec.ts` |
| US2-7 state words | The focus block reads "Em andamento" and the others "Pendente" | Vitest |
| US3-1 beats | 4/4 gives 4 `.metronome-mark`; 3/4 gives 3 | Vitest; Playwright `practice-metronome.spec.ts` |
| US3-2 / SC-004 coincidence | `.metronome-mark` computed `transition-duration` is `0s` and has no transform; probe `late` p95 ≤ 17 ms; click spacing within 5 ms (existing timing spec) | Playwright `practice-metronome-timing.spec.ts` |
| US3-3 +5 | `#metronome-bpm` 101 and `#tempo-log-add` "Registrar 101 bpm limpo" | Vitest; Playwright |
| US3-4 tokens | `#tempo-log-list > li.tempo-token` items are oldest to newest, each with date, value and `#tempo-entry-delete-*`; `#tempo-log-hint` holds `#metronome-origin` and `#metronome-target`; with no entries, `#tempo-log-empty` | Vitest; Playwright `practice-tempo-log.spec.ts`, `practice-tempo-origin.spec.ts` |
| US3-5 pending | Offline log: a token with `data-pending=true` and pending text; sent on reconnect without duplicates | Playwright `practice-tempo-offline.spec.ts` |
| US3-6 preserved behavior | Timing, bounds, tap, offline and mute while video plays | Existing `practice-metronome*.spec.ts`, Vitest `practice_metronome.test.ts` (unchanged logic) |
| US3-7 hidden | A block without the metronome or without both tempos has no `#metronome` and no `#tempo-log` | Vitest; Playwright `practice-tools.spec.ts` |
| US4-1 tabs | `#practice-tool-tabs[role=tablist]` > `#practice-tool-tab-metronome[role=tab][aria-selected=true]`; the panel is `role=tabpanel` | Vitest; Playwright `practice-screen.spec.ts` |
| US4-2 no tools | `#practice-tools-none` is one sentence with `a#practice-tools-plan-link[href=/plan]`; no tablist; no "em breve" text | Vitest; Playwright `practice-tools.spec.ts` |
| US4-3 clip failure | `#practice-player-failure` says what happened and what to do; the timer and metronome keep running | Playwright `practice-clips-failures.spec.ts` |
| US4-4 tab keys | ArrowLeft/Right/Home/End keep the single tab selected and focused | Vitest; Playwright |
| US4-5 player placement | At 1440, `#practice-material` is inside `#practice-main`, after `#practice-focus` and before `#tempo-log`, and not inside `#practice-tools-column` | Vitest; Playwright |
| US5-1/2/3 summary | `#practice-summary.card-emphasis`, keyboard focus on `#practice-summary-heading`; opening on a completed day shows the summary; restarting a completed block shows the timer card again | Vitest; Playwright `practice-summary.spec.ts`, `practice-today.spec.ts` |
| US6-1/2 rest, no plan | `#practice-rest-*` and `#practice-no-plan` unchanged | Playwright `practice-rest.spec.ts`, ExUnit `practice_live_test.exs` |
| US6-3/4 / SC-002 widths | At 320, 375, 768, 1024, 1440 and 1920, `scrollWidth <= innerWidth`; at 1440 the three columns share one row (same `top`), with list ≈ 260, tools ≈ 340 and main the rest; at 320 they stack list → main → tools | Playwright `practice-screen.spec.ts` (`e2e/support/layout.ts`) |
| SC-007 contrast and targets | axe AA in dark and light at 320 and 1440; every button/link/tab in `#practice-engine` has a box ≥ 44 high | Playwright `practice-a11y.spec.ts`, `practice-screen.spec.ts` |
| SC-008 2 s | Existing `practice-performance.spec.ts` | Playwright |
| Styles | A `@tokens-only practice-screen` block exists with no raw lengths, color literals, legacy vars or `@apply`; the legacy `.practice-*` grid rules are gone | ExUnit `stylesheet_tokens_test.exs` |
| Catalog | New and revalued keys exist in pt-BR and en; removed keys are unused | ExUnit `catalog_coverage_test.exs`; Vitest `catalog.test.ts` |

## 5. Pre-merge manual verification (operator, not tasks)

These checks go under `### Pre-merge manual verification` in `tasks.md`. They are not checkbox tasks.

- Compare `/practice` at 1440 in the dark theme against `docs/system-design/screens/session.png`: columns, timer card, transport, tabs, metronome panel, tempo tokens and the player. Record the result in the PR description.
- Do a screen reader pass (VoiceOver or NVDA) to confirm three things: the running timer is silent, "Tempo esgotado." is announced once, and the tab and the block selection are announced.
- On a real device, check by ear and eye that the beat circle and the click coincide, including with a video playing.
- Resize a real browser window from 1920 down to 320 and confirm the columns stack with no sideways scroll.
