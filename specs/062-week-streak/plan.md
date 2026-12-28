# Implementation Plan: Practice week streak

**Branch**: `feature/062-week-streak` | **Date**: 2026-12-28 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/062-week-streak/spec.md` (breakdown
`011-practice-habit/001-week-streak.md`, feature 001 of wave 011).

## Summary

Show signed-in guitarists how many weeks in a row they have practiced (a week counts with at least one
completed session, Monday to Sunday in the Progress screen's zone), their longest streak and the
practiced days of this week, on the Progress screen and in the end-of-session summary, with
encouraging copy in every state (running, not yet this week, ended, never practiced).

Technical approach (research.md):

- **Server, derived only** (R-01–R-03): a pure `Fretmonk.Progress.Streak` module computes the
  figures from the sorted list of counted-week Mondays; `Fretmonk.Progress.streak/2` (Progress view
  model) and `Fretmonk.Progress.streak_snapshot/2` (device snapshot) feed it with one indexed query
  on the existing `practice_sessions.date`. No table, column, migration, backfill, tier check or
  measurement event.
- **Progress screen** (R-04): `ProgressLive` loads the streak once per mount against the current
  (base) week, with its own failure handling; a new `<.week_streak>` function component in
  `FretmonkWeb.ProgressComponents` sits above the week bar and never follows week navigation.
- **Session summary** (R-05–R-07): the existing practice `load` reply carries a streak snapshot; the
  `PracticeEngine` hook keeps it per account in a new IndexedDB store `streaks` and projects the
  summary figures (snapshot + session just finished) with a pure client module
  `assets/js/practice/streak.ts`, offline or online. When the outbox confirms the
  `session_completed` fact, the hook asks for a fresh snapshot with a new `streak` event and redraws
  the streak part, so Progress and summary agree (FR-023).
- **UI** (R-08, R-09): new domain component "Week streak" (03-domain-components.md § 31) built from
  Card, Stat and Small marks; strings in Gettext and the client catalog, PT and EN, with plurals and
  an automated scan for words of loss or urgency.

Assumptions recorded (spec is clarified; these are plan-level choices):

- The streak block sits **above** the week bar on Progress, so it reads as "now", not as part of the
  browsed week. Rejected: inside the stats row (would look like a per-week number).
- The snapshot is computed at practice `load` time and the client always adds the session just
  finished; the server snapshot replaces it after the fact is confirmed. Rejected: returning the
  streak from `POST /practice/facts` (widens a shared idempotent contract).
- In FR-012's "previous week" case, this week's days on the device come from pending
  `session_completed` facts in the outbox plus today (R-07). Rejected: a separate local log.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5 (pinned in `mise.toml`); TypeScript for the
practice engine hook; Node 24.23 (`mise.toml`) for assets and Playwright.

**Primary Dependencies**: Phoenix 1.8 + Phoenix LiveView (Progress screen, practice shell), Ecto /
Postgrex, Gettext (server copy); existing client i18n catalog (`assets/js/i18n`), existing IndexedDB
`PracticeStore` (`assets/js/practice/store.ts`); Oban untouched (no job added); Google sign-in
untouched (feature does not touch identity).

**Storage**: PostgreSQL 18 via Docker Compose service `db` (localhost:5432, `pg_isready`
healthcheck, `docker compose up --wait`); read-only use of `practice_sessions` with the existing
`practice_sessions_user_id_date_index`. Device: IndexedDB `guitar-ritual` DB_VERSION 1 → 2, new
object store `streaks` keyed by `owner_id` (data-model.md § 3).

**Testing**: ExUnit (pure streak rules, query, LiveView, practice protocol, copy scan); Vitest
(`npm --prefix assets test`) for `streak.ts` projection, rendering, store and catalog scan;
Playwright 1.65.2 targeted runs with `npm --prefix e2e run test:only -- <pattern>`; final gate
`scripts/check.sh fast`.

**Target Platform**: Phoenix web app on one Linux node (Fly), evergreen desktop and mobile browsers,
320–1920 points wide.

**Project Type**: Web application (Phoenix monolith: server contexts + LiveView + TypeScript hooks).

**Performance Goals**: streak block loads with the Progress screen within 2 s for five years of daily
sessions (SC-004); the query returns ≤ ~261 Mondays and scans ≤ ~1,830 index rows per account. The
summary projection is synchronous and local (no round trip before the summary appears).

**Constraints**: offline-capable summary (Principle I, FR-012); never delays or interrupts a session
(FR-021); no new stored user facts (FR-020); owner-only reads; no tier dependency (FR-015); every
string from catalogs in PT and EN (FR-018); state never by color alone (FR-019).

**Scale/Scope**: up to 1,000 users / 100 concurrent (constitution VI). Two screens touched
(`/progress`, `/practice` summary), no new route; ~3 new server modules/functions, 1 new client
module, 1 new function component, ~20 catalog keys, 2 new Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution 1.9.0. Initial check and post-design re-check both pass; no violation.

- [x] **I. Practice never stalls** — the summary is drawn locally from a cached snapshot plus the
  session just finished; offline or with no snapshot it shows "session saved" with no error; a
  streak failure (`streak: null`, `retry`) never blocks `load`, the session or the summary (R-05,
  contracts/practice-streak-protocol.md).
- [x] **II. Server is the source of truth, timing on device** — figures are computed on the server
  from `practice_sessions`; the device only caches the server snapshot and adds its own finished
  session, never guessing other devices; every query is scoped to `scope.user.id`; no per-event
  round trip in the session.
- [x] **III. Timing and audio accuracy** — N/A: the feature adds no timer, metronome, tuner,
  recorder or video behavior; the summary renders after the session ends.
- [x] **IV. Privacy and untrusted content** — no new stored fact; the streak is visible only to its
  owner, absent from publications, plan copies, public pages, exports and measurement events; the
  device snapshot holds only counts and weekdays and is purged by `removeOwner`.
- [x] **V. Accessible and bilingual** — PT/EN catalogs with plurals (Gettext `ngettext`, client
  `tn`); day states by shape and text and announced to assistive technology; fixed reading order;
  320–1920 points; reduced motion respected (contracts/ui-streak.md).
- [x] **VI. Agnostic specs, decisions in the plan, simplest solution** — spec stays agnostic;
  derivation at read time with one indexed query is the simplest design for the target scale (no
  cache table, no job).
- [x] **VII. Autonomous development** — artifacts produced by the pipeline; every rule is verifiable
  from spec, plan and tasks (tests named in contracts and quickstart).
- [x] **VIII. Design system conformance** — new domain component documented in
  `docs/system-design/03-domain-components.md` § 31; Progress and Practice session rows of
  `06-screens.md` record the composition (no picture shows the streak); tokens only, no danger
  color, no new accent fill (audit allowance for `/practice` unchanged); no new route, so the
  registry gains no row, and the runtime audit already visits `/progress` and `/practice`.
- [x] **IX. Free practice, fair Pro** — the streak is free and identical on Free and Pro, computed
  from the whole history; the tier module (`Fretmonk.Entitlements`) gains nothing.
- [x] **Technology stack** — Elixir/Phoenix context (`Fretmonk.Progress`), PostgreSQL, LiveView for
  Progress, TypeScript hook for the practice engine, IndexedDB for device data, Gettext + client
  catalog; no deviation.
- [x] **Repository language** — all artifacts in en-US; PT strings only in catalogs.
- [x] **Screens named with pictures and sections** — Progress: `docs/system-design/screens/progress.png`;
  Practice session summary: `docs/system-design/screens/session.png`; built from 02 § 5 (Card and
  well), § 10 (Stat), § 11 (Small marks); 03 § 17 (Minutes per day chart, neighbor) and new § 31;
  04 § 1.4 (reference widths), § 3.2 (offline), § 4.3–4.5 (semantics, announcements, not relying on
  color), § 5.1–5.2 (voice, copy rules), § 6 (catalogs).
- [x] **Route registry / conformance audit task** — N/A for a new row: no route is added or changed;
  the existing `/progress` and `/practice` rows are updated in `06-screens.md` and the targeted
  `design-conformance-layout` run is part of the final gate.
- [x] **Browser tests** — two new specs land in existing groups by name (`progress-streak` →
  `plans`, `practice-streak-summary` → `practice`), each group stays far below 400 tests; only
  `test:only` targeted runs and `scripts/check.sh fast` are scheduled; the full suite is left to CI.
- [x] **Manual verification** — the 1440/320 picture comparison and screen-reader pass go to
  `### Pre-merge manual verification` in tasks.md, not as checkbox tasks.
- [x] **Tooling** — no new tool; everything is in `mise.toml` / `.autonomous.toml` already.

## Project Structure

### Documentation (this feature)

```text
specs/062-week-streak/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01..R-11
├── data-model.md        # Phase 1: derived entities, snapshot, projection, states
├── quickstart.md        # Phase 1: automated checks and manual scenarios
├── contracts/
│   ├── progress-streak-context.md   # Server functions and test obligations
│   ├── practice-streak-protocol.md  # load reply field, `streak` event, device store, client module
│   └── ui-streak.md                 # DOM ids, states, catalog keys, banned words, layout
├── checklists/          # From specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── progress.ex                         # + streak/2, streak_snapshot/2 (queries, view model)
└── progress/
    └── streak.ex                       # NEW pure rules: compute/2, state/1
lib/fretmonk_web/
├── live/progress_live.ex               # load streak in ensure_base/1; streak_failed?; render block
├── live/practice_live.ex               # load reply gains streak (rescued to nil); handle_event("streak")
├── components/progress_components.ex   # NEW <.week_streak> function component
├── controllers/test_support_controller.ex  # NEW POST /__test__/practice/sessions/seed (test builds)
└── router.ex                           # test-only route above
priv/gettext/{default.pot,en,pt_BR}/    # progress.streak.* entries
assets/js/
├── practice/streak.ts                  # NEW projectStreak, renderStreak
├── practice/store.ts                   # DB_VERSION 2, `streaks` store, get/putStreak, removeOwner
├── practice/engine.ts                  # keep snapshot from load; push `streak` after confirm/reconnect
├── practice/render.ts                  # renderSummary inserts #practice-summary-streak
└── i18n/locales/{en-US,pt-BR}.json     # practice.summary.streak.*
assets/css/app.css                      # week-streak styles with --fm-* tokens only
assets/test/
├── practice_streak.test.ts             # NEW projection, render, catalog scan
└── practice_streak_store.test.ts       # NEW streaks store and removeOwner
test/fretmonk/progress/
├── streak_test.exs                     # NEW ≥ 12 histories
├── streak_query_test.exs               # NEW DB, zone, Free, deleted plan, tempo-only
└── performance_test.exs                # + five years of daily sessions
test/fretmonk_web/
├── live/progress_live_test.exs         # + streak states, navigation, failure
├── live/practice_live_test.exs         # + load streak, streak event
└── streak_copy_test.exs                # NEW banned-word scan of Gettext entries
e2e/
├── support/progress.ts                 # + seedCompletedSessions helper
├── tests/progress-streak.spec.ts       # NEW (plans group)
└── tests/practice-streak-summary.spec.ts  # NEW (practice group)
docs/system-design/
├── 03-domain-components.md             # + § 31 Week streak
└── 06-screens.md                       # Progress and Practice session rows
```

**Structure Decision**: the existing Phoenix monolith layout is kept. Domain logic goes in the
`Fretmonk.Progress` context (`lib/fretmonk/progress.ex`, `lib/fretmonk/progress/`), web in
`lib/fretmonk_web/live/` and `lib/fretmonk_web/components/`, the client in `assets/js/practice/`,
tests in `test/fretmonk/progress/`, `test/fretmonk_web/live/`, `assets/test/` and `e2e/tests/`,
design docs in `docs/system-design/`. All these directories exist; only files are added.

## Phase 0: Research

Complete — [research.md](./research.md). Every Technical Context field was resolved from the constitution and the existing code.

## Phase 1: Design and contracts

Complete — [data-model.md](./data-model.md), [contracts/](./contracts/),
[quickstart.md](./quickstart.md). Post-design Constitution Check re-run: all gates still pass.

## Complexity Tracking

No constitution violation; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| None | — | — |
