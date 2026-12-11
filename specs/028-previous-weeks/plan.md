# Implementation Plan: Previous Weeks on the Progress Screen

**Branch**: `feature/028-previous-weeks` | **Date**: 2026-12-11 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/028-previous-weeks/spec.md`

## Summary

Let the user browse earlier weeks on the existing Progress screen (027), one week per step, from
the current week back to the earliest week holding their data (sign-up week or older data). A week
bar above the stat tiles holds "Previous week" / "Next week" icon buttons and a catalog-formatted
date-range label ("Nov 24 – 30" / "24 – 30 de nov.") in a polite live region. Totals and the
seven-day chart follow the selected week with the same counting rules; past weeks mark no day as
today and use past-week wording; empty weeks show zeros plus a neutral message; the per-exercise
section stays all-time and unchanged. The week is in the address (`/progress?week=YYYY-MM-DD`).

Technical approach: `FretmonkWeb.ProgressLive` gains `handle_params/3` and two server events
(`previous_week`, `next_week`) that step from the last requested Monday and `push_patch`, so label,
totals, chart and empty message land in one diff and fast presses apply in order (research R-01,
R-02). `Fretmonk.Progress` gains `week_for/2`, `earliest_monday/2` and the pure
`normalize_week/3`; its tempo count becomes an index-friendly half-open UTC range computed in
PostgreSQL (R-06). A pure `FretmonkWeb.WeekLabel` builds visible and accessible labels from Gettext
patterns and month msgids (R-07). No migration, no new dependency, no TypeScript change.

**Assumptions recorded** (headless run, no human to confirm):

- Unavailable controls use `aria-disabled="true"` rather than the `disabled` attribute so keyboard
  focus is not lost when the user reaches a bound (R-11). Rejected: native `disabled` (focus drops
  to `<body>`).
- In sample mode a `?week=` parameter is ignored and the address is left as is (R-13). Rejected:
  rewriting the address to `/progress` (an action the spec does not ask for).
- The five-year performance test seeds 2026-01-05 … 2031-01-04 with a synthetic base week, because
  `practice_tempo_entries` has a `logged_at >= 2026-01-01` plausibility check (R-08). Rejected:
  dropping that constraint (unrelated schema change; it deletes nothing, so FR-011 holds).
- Earliest week is computed once per mount; data added later can only be newer, so it never moves
  the bound (R-04).

## Technical Context

**Language/Version**: Elixir 1.20.5 / Erlang OTP 28.5 (pinned in `mise.toml`); Node 24.23 for the asset build and Playwright (no TypeScript source change).

**Primary Dependencies**: Phoenix 1.8, Phoenix LiveView 1.1 (`handle_params/3`, `push_patch/2` with `replace: true`), Ecto SQL / Postgrex, Gettext; Oban present but unused by this feature (no background work); Playwright 1.65.2 with `@axe-core/playwright`.

**Storage**: PostgreSQL 18 as Docker Compose service `db` (port 5432, `pg_isready` healthcheck; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). Reads `users`, `practice_sessions`, `practice_tempo_entries`, `exercises`, `plans`, `plan_blocks`; no migration (data-model.md).

**Testing**: ExUnit (DataCase for `Fretmonk.Progress` incl. a five-year performance test and a retention test; ConnCase + LiveViewTest + LazyHTML for `ProgressLive`; plain ExUnit for `WeekLabel`), Playwright for keyboard/history e2e, 320-px layout and axe a11y. No Vitest change.

**Target Platform**: One Phoenix node serving evergreen browsers, 320–1920 points wide.

**Project Type**: Web application (Phoenix monolith, LiveView screens, TypeScript hooks for practice).

**Performance Goals**: Any week's totals + exercise rows in < 2 s for five years of daily data (FR-012; expected tens of ms); per navigation 3 small queries (existence, sessions per day, tempo count) — exercise rows not reloaded.

**Constraints**: Week placement in the device zone (fallback America/Sao_Paulo) computed in PostgreSQL; label/totals always consistent (one diff per week); WCAG 2.x AA; all texts in PT/EN catalogs, no OS month names; `--fm-*` tokens only; no new hex/npm dependency.

**Scale/Scope**: ≤ 1000 users, ≤ 100 concurrent; one screen extended, three context functions, one label module, ~45 msgids.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls** — The practice session is not touched; Progress only reads server-held facts, and failures show "what happened and what to do" with a retry to the same week, no error codes (R-10).
- [x] **II. Durable data on the server, timing on the device** — Week totals and bounds are computed server-side from durable facts; every query is scoped by `scope.user.id` (FR-015, tested); no timing or audio path involved.
- [x] **III. Timing and audio accuracy** — N/A: the feature adds no timer, metronome, tuner, recorder or video behavior; it is a read-only screen.
- [x] **IV. Privacy and untrusted content** — Only the owner's data; exercise names still render through HEEx escaping; queries keep `log: false`; the URL carries only a date; no measurement added.
- [x] **V. Accessible and bilingual** — Buttons with catalog accessible names, 44-point targets, `aria-disabled` announced and kept focusable (R-11), polite live label with a full-range sentence (R-12), state never by color alone, no new motion, 320–1920 layout; every string (labels, month names, messages) in PT/EN Gettext as whole sentences.
- [x] **VI. Agnostic specs, decisions in plan** — Spec stays behavior-only; technical choices live here and in research.md; simplest design: no table, no dependency, no client code, no async machinery.
- [x] **VII. Autonomous development** — Built by the autonomous pipeline with spec/plan/tasks; the 1440/320 picture comparison is pre-merge manual verification, everything else (ExUnit, Playwright) is automated as tasks.
- [x] **VIII. Design system conformance** — Week bar built from the documented circular icon button (`.icon-button-circular-outline`, `<.icon>` hero chevrons) and `--fm-*` tokens; the bar is a deviation from `Progresso.dc.html`, recorded with its states (current, past, empty, earliest, loading, error) in `docs/system-design/06-screens.md` in the same PR; Playwright layout spec covers overflow, targets and alignment.
- [x] **Technology Stack** — Elixir/Phoenix context `Fretmonk.Progress`, PostgreSQL, LiveView for Progress (as the stack table names), Gettext PT/EN; no Oban job needed.
- [x] **Repository language** — All artifacts and commit messages in en-US; Portuguese only inside catalogs (the PT strings in contracts are catalog values).

**Post-design re-check (after Phase 1)**: unchanged — all gates pass. The design adds no table,
no dependency and no client engine; the only query change (R-06) narrows the tempo count to the
week's range. No violations to justify.

## Project Structure

### Documentation (this feature)

```text
specs/028-previous-weeks/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01..R-16
├── data-model.md        # Phase 1: read tables, week/summary maps, page state, label rules
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── progress-context.md     # Fretmonk.Progress additions (week_for, earliest_monday, normalize_week)
│   └── ui-week-navigation.md   # address, events, DOM ids, msgids, layout/a11y
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
└── progress.ex                         # CHANGED: week current?/nil today_weekday, week_for/2,
                                        #   earliest_monday/2, normalize_week/3, summary current?/empty?,
                                        #   range-bounded count_tempos

lib/fretmonk_web/
├── live/progress_live.ex               # CHANGED: handle_params/3, previous_week/next_week events,
                                        #   base_week/earliest_monday/requested_monday assigns, week bar,
                                        #   empty message, past-week wording, retry to week address
├── components/progress_components.ex   # CHANGED: week_nav/1 component; day_chart caption for past weeks;
                                        #   chart subtitle id
└── week_label.ex                       # NEW: pure visible/accessible week label from Gettext patterns

assets/css/app.css                      # CHANGED: .progress-week-nav, label, empty message (tokens only)

priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}  # CHANGED: new msgids

test/fretmonk/progress_test.exs                    # CHANGED: past-week summaries, range count, owner isolation
test/fretmonk/progress/week_navigation_test.exs    # NEW: normalize_week/3, earliest_monday/2, week_for/2, retention
test/fretmonk/progress/performance_test.exs        # NEW: five-year seed, < 2 s per week
test/fretmonk_web/week_label_test.exs              # NEW: PT/EN label formats
test/fretmonk_web/live/progress_live_test.exs      # CHANGED: navigation, params, empty, sample, failure
test/support/practice_fixtures.ex                  # CHANGED (if needed): bulk seed helpers

e2e/tests/progress.spec.ts                         # CHANGED: keyboard navigation, history, reload
e2e/tests/progress-layout.spec.ts                  # CHANGED: week bar at 320 px, 44-px targets
e2e/tests/a11y.spec.ts                             # CHANGED: past/empty/earliest week states
e2e/support/progress.ts                            # CHANGED: multi-week seeding helpers

docs/system-design/06-screens.md                   # CHANGED: Progress row — week bar deviation and states
```

**Structure Decision**: Phoenix monolith, existing layout. Domain logic stays in
`lib/fretmonk/progress.ex`; web code in `lib/fretmonk_web/` (`live/`, `components/`, plus the new
`week_label.ex` at the web root next to `navigation.ex`); styles in `assets/css/`; catalogs in
`priv/gettext/`; server tests in `test/fretmonk/` (with `test/fretmonk/progress/`) and
`test/fretmonk_web/` (`live/`); browser tests in `e2e/tests/` with helpers in `e2e/support/`; design
docs in `docs/system-design/`. All of these directories already exist.

## Complexity Tracking

No constitution violations. Choices recorded for the `analyze` gate:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| Server events + `push_patch` instead of `<.link patch>` | Fast presses must apply in order, one step from the last requested week (R-02) | Links carry hrefs from the last render; two quick presses request the same week |
| `aria-disabled` instead of `disabled` on bound controls | Keyboard focus must stay on the control at the earliest/current week (R-11) | Native `disabled` drops focus to the document body |
| Own `WeekLabel` with 24 month msgids and 8 patterns | Clarification forbids OS month names; formats differ per language (R-07) | `Calendar.strftime` is English-only; `ex_cldr` is a new dependency for 24 strings |
| Performance test on a 2026–2031 synthetic window | Tempo table's `logged_at >= 2026-01-01` check makes real five-years-back seeds impossible (R-08) | Dropping the check is an unrelated schema change weakening an integrity guard |
