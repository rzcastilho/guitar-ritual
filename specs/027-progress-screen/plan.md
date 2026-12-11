# Implementation Plan: Weekly Progress Screen

**Branch**: `feature/027-progress-screen` | **Date**: 2026-12-11 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/027-progress-screen/spec.md`

## Summary

Add a read-only **Progress** screen at `/progress` (last main-menu destination, after Gallery) that
shows, for the current Monday–Sunday week in the device's time zone (fallback America/Sao_Paulo),
minutes in completed sessions, completed sessions and tempos logged, a seven-day minutes chart
with today marked in text, and a per-exercise tempo section over all history (last, first, entries,
target from the active plan's last block or the exercise default, remaining, and an accessible
progress bar). With no data ever, a tagged fixed sample week is shown. The end-of-session summary
gains a link to the screen.

Technical approach: a server-rendered `FretmonkWeb.ProgressLive` in the existing `:frame`
live_session, backed by a new owner-scoped `Fretmonk.Progress` context. The device's zone and
local date reach the server as LiveSocket connect params (the dead render shows only a loading
placeholder); zone conversion is done by PostgreSQL (`AT TIME ZONE`, zone validated against
`pg_timezone_names`), so no time zone dependency is added and the server's own zone never matters.
No schema change. Details in [research.md](research.md).

**Assumptions recorded** (no human available to confirm):

- The device's `today` is trusted within the existing practice date window (as Practice does),
  falling back to server time in the resolved zone; rejected alternative: server-only "today",
  which would make the pinned-clock week-boundary e2e scenarios impossible (R-03).
- The empty-state copy keeps the spec's "Log clean tempo" wording even though the practice control's
  current label is "Log {bpm} bpm clean"; the msgid is separate, so aligning it later is a catalog
  edit only.
- Sample minutes are fixed 45/50/40 regardless of today's weekday (spec), deviating from the design
  script, which hides future sample days; recorded in `06-screens.md`.

## Technical Context

**Language/Version**: Elixir 1.20.5 / Erlang OTP 28.5 (pinned in `mise.toml`); TypeScript ~5.9 on Node 24.23 for the client changes.

**Primary Dependencies**: Phoenix 1.8, Phoenix LiveView 1.1, Ecto SQL 3.13 / Postgrex, Gettext 1.0, Oban 2.20 (unused by this feature: no background work), Vitest 3, Playwright 1.65.2 with `@axe-core/playwright`.

**Storage**: PostgreSQL 18 (Docker Compose service `db`, port 5432, `pg_isready` healthcheck). Reads existing `practice_sessions`, `practice_tempo_entries`, `exercises`, `plans`, `plan_blocks`; no migration.

**Testing**: ExUnit (DataCase for `Fretmonk.Progress`, LiveViewTest + LazyHTML for `ProgressLive`), Vitest + happy-dom for `time_zone.ts` and the practice summary, Playwright for e2e, layout (320 px, 44-point targets, container alignment) and axe a11y.

**Target Platform**: Single Phoenix node (Fly.io) serving modern evergreen browsers, 320–1920 points wide.

**Project Type**: Web application (Phoenix monolith with LiveView screens and TypeScript hooks).

**Performance Goals**: Screen data in ≤ 4 bounded queries per mount (zone check, existence checks, week totals, rows + targets); p95 mount < 200 ms for a user with ~5k tempo entries; readable within 5 s (SC-001).

**Constraints**: Week/day results independent of server and DB session time zones (SC-006); no live push (FR-019); WCAG 2.x AA, no info by color alone; all strings from PT/EN catalogs with plurals; `--fm-*` tokens only; no new hex/npm dependency.

**Scale/Scope**: ≤ 1000 users, ≤ 100 concurrent; one new screen, one new context, one menu item, one summary link.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls** — Practice is untouched except a static link in the summary; Progress reads only server-held facts and pending offline facts appear once synced (FR-019), so no practice path waits on it.
- [x] **II. Durable data on the server, timing on the device** — All values are computed server-side from durable facts; every query is scoped by `%Scope{}` user id (FR-015); no timing/audio involved.
- [x] **III. Timing and audio accuracy** — N/A: the screen has no timer, metronome, tuner, recorder or video; the practice engine change is one anchor element outside any timing path.
- [x] **IV. Privacy and untrusted content** — Screen is private to the owner (not part of publications); exercise names render as escaped plain text via HEEx; DOM ids never embed names; queries use `log: false`; no usage measurement added.
- [x] **V. Accessible and bilingual** — Days keyboard-focusable with "<day>: <n> min" on hover/focus, text alternative for the chart, today in bold + caption, progressbar with min/max/value and full accessible name, ≥ 44-point targets, reduced motion, 320–1920 layout; all texts in Gettext PT/EN (client link in the TS catalog) with `ngettext` plurals and whole sentences.
- [x] **VI. Agnostic specs, decisions in plan** — Spec stays behavior-only; stack choices live here; simplest design (no new tables, no dependency, no client engine) for one-node scale.
- [x] **VII. Autonomous development** — Built by the autonomous pipeline with spec/plan/tasks artifacts; picture comparison is listed as pre-merge manual verification, not a task.
- [x] **VIII. Design system conformance** — Built from `Progresso.dc.html`/`progress.png` and 03 §17–18 with `--fm-*` tokens; selected menu state reuses `main_nav`; `06-screens.md` updated in the same PR (route `/progress`, states: loading, sample, no tempo entries, populated, deleted row, reached target, load failed; recorded deviations); Playwright layout specs automate overflow, targets and alignment.
- [x] **Technology Stack** — Elixir/Phoenix context `Fretmonk.Progress`, PostgreSQL, LiveView for Progress (named in the stack table), Gettext + client catalog; no Oban job needed (no background work).
- [x] **Repository language** — All artifacts and commit messages in en-US; Portuguese only inside catalogs.

**Post-design re-check (after Phase 1)**: unchanged — all gates pass; the design added no table,
no dependency and no client engine. No violations to justify.

## Project Structure

### Documentation (this feature)

```text
specs/027-progress-screen/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01..R-14
├── data-model.md        # Phase 1: read entities and derived views
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── progress-context.md    # Fretmonk.Progress API + Meter examples
│   └── ui-progress-screen.md  # connect params, DOM ids, msgids, states
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── progress.ex                    # NEW context: resolve_week/3, week_summary/2, exercise_rows/1, has_data?/1
├── progress/meter.ex              # NEW pure bar-fill math
├── progress/sample.ex             # NEW fixed sample week (msgid names)
└── practice.ex                    # CHANGED: public date_in_window?/1 extracted from check_window

lib/fretmonk_web/
├── live/progress_live.ex          # NEW LiveView (loading / sample / real / failed)
├── components/progress_components.ex  # NEW stat tile, day chart, tempo row
├── navigation.ex                  # CHANGED: :progress destination after :gallery
└── router.ex                      # CHANGED: live "/progress", ProgressLive in :frame

assets/
├── css/app.css                    # CHANGED: progress chart/row styles on --fm-* tokens
├── js/app.ts                      # CHANGED: params function with time_zone/today
├── js/time_zone.ts                # CHANGED: connectZoneParams()
├── js/practice/render.ts          # CHANGED: summary progress link
├── js/i18n/locales/{en,pt-BR}.json  # CHANGED: practice.summary.progress_link
└── test/{time_zone,practice_render}.test.ts  # CHANGED

priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}  # CHANGED

test/fretmonk/progress_test.exs, test/fretmonk/progress/meter_test.exs   # NEW
test/fretmonk_web/live/progress_live_test.exs                            # NEW
test/fretmonk_web/navigation_test.exs                                    # CHANGED
test/support/practice_fixtures.ex                                        # CHANGED: session/entry fixtures with date, logged_at

e2e/tests/progress.spec.ts, e2e/tests/progress-layout.spec.ts            # NEW
e2e/tests/a11y.spec.ts                                                    # CHANGED: /progress states
e2e/support/progress.ts                                                   # NEW seeding helpers

docs/system-design/06-screens.md   # CHANGED: Progress row → Built, states, deviations
```

**Structure Decision**: Phoenix monolith, existing layout. Domain code goes in `lib/fretmonk/`
(new `progress.ex` + `progress/`), web code in `lib/fretmonk_web/` (`live/`, `components/`,
`navigation.ex`, `router.ex`), client code in `assets/js/`, server tests in `test/fretmonk/` and
`test/fretmonk_web/live/`, client tests in `assets/test/`, browser tests in `e2e/tests/` with
helpers in `e2e/support/`, catalogs in `priv/gettext/` and `assets/js/i18n/locales/`, design docs in
`docs/system-design/`. All of these directories already exist.

## Complexity Tracking

No constitution violations. Design choices that could look like extra complexity, recorded for the
`analyze` gate:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| Zone conversion in PostgreSQL (`AT TIME ZONE`, `pg_timezone_names`) | Device zone must decide day/week with correct DST; no Elixir tz database in the project | Adding `tz`/`tzdata` is a new dependency; client-sent UTC offsets break across DST within a week |
| LiveSocket `params` becomes a function | Fresh zone/date on every LiveView join, including live navigation | A per-screen hook pushing the zone adds a round trip and client code for two values |
| Device-supplied `today` within the practice date window | Pinned-clock e2e week-boundary scenarios; same trust model as Practice | Server-only "today" cannot be driven by Playwright's browser clock |
