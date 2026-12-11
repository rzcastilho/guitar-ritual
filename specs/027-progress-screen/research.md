# Research: Weekly Progress Screen

**Feature**: `027-progress-screen` | **Date**: 2026-12-11 | **Plan**: [plan.md](plan.md)

Each item resolves an open technical question from the plan's Technical Context. Format:
Decision / Rationale / Alternatives considered.

## R-01. Rendering model: server-rendered LiveView, no client engine

**Decision**: `FretmonkWeb.ProgressLive` renders the whole screen on the server (HEEx), mounted in the
existing `live_session :frame` at `/progress`. No new TypeScript hook draws the screen. The only
client change is the LiveSocket `params` function (R-02) and one link in the practice summary
(R-10).

**Rationale**: The constitution's stack table lists Progress among the LiveView CRUD screens. The
screen is read-only, computed once at load (FR-019), and needs no timing or audio, so Principle II
puts it on the server. Server rendering also makes every value plain text in the DOM for assistive
technology (SC-003) without a client catalog round trip.

**Alternatives considered**: A TypeScript hook that renders from a JSON payload, as the practice
screen does — rejected: duplicates i18n into the client catalog and adds a hook for a static view.

## R-02. Getting the device time zone and "today" to the server

**Decision**: Change the LiveSocket `params` option in `assets/js/app.ts` from a static object to a
function evaluated on every LiveView join:
`() => ({_csrf_token, time_zone: <Intl resolved zone or "">, today: localDateFor().date})`.
`ProgressLive.mount/3` reads them with `get_connect_params/1` only when `connected?/1`. The dead
(HTTP) render never computes numbers: it shows the loading placeholder (FR-002, edge case "until
the device's zone is known"). The helper building the params lives in `assets/js/time_zone.ts`
(`connectZoneParams()`), next to `localDateFor`, so the fallback rule stays in one place and is
covered by Vitest.

**Rationale**: Connect params are sent with each view join (including live navigation), so a user
navigating from Practice to Progress gets a fresh zone and date with no extra hook or event. The
date is computed by the browser exactly as the practice screen does (R-03 of 016), so the
`page.clock`-pinned Playwright specs drive the week deterministically.

**Alternatives considered**:
- A `phx-hook` that pushes `"zone"` after mount — rejected: an extra round trip and a hook for two
  values that connect params already carry.
- Storing the zone on the user — rejected by the spec clarification (no zone is stored on the
  user).
- A cookie set by JS — rejected: stale across zone changes, and not available on the first visit.

## R-03. Validating `today` sent by the device

**Decision**: The server accepts the device's `today` when it is a valid ISO date within
`practice_date_window_days` (already configured: 1 by default, widened in `config/e2e.exs`) of the
server's UTC date from `Fretmonk.Clock.utc_now/0`. Otherwise it derives today from
`Fretmonk.Clock.utc_now/0` converted to the resolved zone in PostgreSQL (R-04). The window check is
shared with `Fretmonk.Practice` by moving the private `check_window` logic into a small public
function (`Fretmonk.Practice.date_in_window?/1`) rather than copying it.

**Rationale**: Same trust model as the practice screen: the device's calendar is the user's
calendar, bounded so a broken clock cannot show a far-away week. The data shown is only the user's
own, so a tampered date leaks nothing (FR-015).

**Alternatives considered**: Always computing today on the server — rejected: Playwright specs pin
the browser clock (not the server's), and week-boundary scenarios (Sunday 23:59) would be
untestable end to end.

## R-04. Time zone arithmetic without a new dependency

**Decision**: All zone conversions run in PostgreSQL. The zone name is resolved once per mount:
`SELECT name FROM pg_timezone_names WHERE name = $1` — if no row (empty, unknown or malformed), the
zone is `America/Sao_Paulo`. Tempo entries are bucketed with
`(logged_at AT TIME ZONE $zone)::date`, which is independent of the database session's `TimeZone`
setting and of the server's OS zone (SC-006). Sessions use their stored `date` column as-is (DM-10:
already the user's local date).

**Rationale**: The project has no Elixir time zone database (`Calendar.UTCOnlyTimeZoneDatabase` is
the default; no `tz`/`tzdata` dep), and AGENTS.md discourages new dependencies. PostgreSQL 18 ships
the IANA database and converts per row with correct DST handling.

**Alternatives considered**:
- Adding `tz` or `tzdata` — rejected: new dependency plus runtime updater, for what one SQL
  expression already does.
- Sending UTC week bounds from the client — rejected: a single offset is wrong for per-day buckets
  across a DST change inside the week.

## R-05. Week bounds

**Decision**: `monday = Date.add(today, 1 - Date.day_of_week(today))`, `sunday = Date.add(monday,
6)`, computed in Elixir from the resolved `today` (ISO weekday, Monday = 1). Sessions: `date
BETWEEN monday AND sunday`. Entries: local date `BETWEEN monday AND sunday` (inclusive covers
Sunday 23:59:59.999).

**Rationale**: Date arithmetic on calendar dates is zone-free once `today` is known; using `date`
comparisons avoids half-open instant ranges entirely.

**Alternatives considered**: Instant ranges in UTC — rejected (see R-04).

## R-06. Context placement

**Decision**: New context module `Fretmonk.Progress` (`lib/fretmonk/progress.ex`) with pure helper
`Fretmonk.Progress.Meter` (`lib/fretmonk/progress/meter.ex`) for the bar math and
`Fretmonk.Progress.Sample` (`lib/fretmonk/progress/sample.ex`) for the fixed sample week. It reads
`practice_sessions`, `practice_tempo_entries`, `exercises`, `plans` and `plan_blocks` with
owner-scoped Ecto queries and `log: false`, like the existing contexts.

**Rationale**: The constitution organizes the backend by component of the logical architecture;
Progress is its own read model and must not grow `Fretmonk.Practice` (already ~450 lines). Owner
scoping by `%Scope{}` first argument matches every other context (Principle II, FR-015).

**Alternatives considered**: Functions inside `Fretmonk.Practice` — rejected for cohesion; a
database view — rejected: no reuse elsewhere and harder to scope by user in tests.

## R-07. Per-exercise aggregation in one query

**Decision**: One grouped query over non-deleted entries of the user, left-joined to `exercises`:

- group key: `exercise_id` when present; otherwise the frozen `exercise_name` (deleted exercise —
  two deleted exercises with the same name share a row);
- `first_bpm = (array_agg(bpm ORDER BY logged_at, inserted_at))[1]`,
  `last_bpm = (array_agg(bpm ORDER BY logged_at DESC, inserted_at DESC))[1]`,
  `entries = count(*)`, `first_at = min(logged_at)`, `name = coalesce(e.name, t.exercise_name)`,
  `deleted = e.id IS NULL`.

The target comes from a second query: the active plan's blocks with
`DISTINCT ON (exercise_id) ... ORDER BY exercise_id, day DESC, position DESC` (last block in week
order, FR-011), and the exercise's `default_target_bpm` as fallback. Rows are sorted in Elixir by
`{first_at, NameKey.normalize(name)}` (FR-006). Ties within one exercise use `inserted_at` (server
receive time), per the clarification.

**Rationale**: Bounded queries (two to four per mount), no N+1, uses the existing
`practice_tempo_entries_user_exercise_logged_index` / `user_logged_index`. Scale (≤ 1000 users,
hundreds to low thousands of entries per user) makes the full-history aggregate cheap.

**Alternatives considered**: Loading all entries and folding in Elixir — acceptable but moves more
rows over the wire; window functions with `DISTINCT ON` per exercise — harder to read than
`array_agg ... [1]`.

## R-08. Bar fill math

**Decision**: `Fretmonk.Progress.Meter.fill(first, last, target) :: 0..100`, integer-only:

- `last >= target` → 100 (reached);
- `target <= first` → 0 (since last < target here);
- otherwise `clamp(div(200 * (last - first) + span, 2 * span), 0, 100)` where `span = target -
  first`, computed only when `last >= first` (else 0). This is round-half-up of
  `100 * (last - first) / span` without floats.

`remaining = target - last` when not reached. Deleted rows have no target and call nothing.

**Rationale**: Exact integer rounding (halves up) per the clarification; never divides by zero;
property-testable with ExUnit (exhaustive over 40..240 triples is cheap).

**Alternatives considered**: `Float.round/1` — rejected: banker's/float edge cases on `.5`.

## R-09. Sample week

**Decision**: `Fretmonk.Progress.Sample.week/0` returns fixed data: minutes Mon 45, Tue 50, Wed 40,
Thu–Sun 0; 3 sessions; 7 tempos; rows *Alternate picking* 88→92→96 (target 120), *Sweep arpeggios*
70→74 (target 90), *Chromatic 1-2-3-4* 60→72 (target 80) — the design source's sample logs. Names
are Gettext msgids (`progress.sample.exercise.*`), translated at render. Sample mode is chosen iff
the user has no completed session and no non-deleted tempo entry, ever (one `EXISTS` query each).
In sample mode "today" is still the real device weekday for the caption and bold label.

**Rationale**: Matches the clarified values (fixed 45/50/40 even when today is Monday, unlike the
design script, which hides future days); the tag "Sample data · complete a session to see yours" is
part of the page text, not an `aria-hidden` decoration.

**Alternatives considered**: Hiding sample days after today (design script behavior) — rejected:
the spec fixes 45/50/40 and 3 sessions.

## R-10. End-of-session summary link

**Decision**: `renderSummary` in `assets/js/practice/render.ts` adds
`<a id="practice-summary-progress-link" href="/progress" class="practice-link">` with catalog key
`practice.summary.progress_link` ("View progress" / "Ver progresso") in `assets/js/i18n/locales/en.json`
and `pt-BR.json`. It is a plain link (full navigation), shown always (offline behaves like any menu
destination).

**Rationale**: The summary is drawn by the practice engine on the client; the design string
`session.summary.progress` already exists in `docs/system-design/strings.*.json`.

**Alternatives considered**: A LiveView `navigate` link — not possible inside the
`phx-update="ignore"` engine container.

## R-11. Main menu

**Decision**: Append `%{id: :progress, path: "/progress", label_key: "menu.progress", title_key:
"page_title.progress", live_views: [FretmonkWeb.ProgressLive]}` to `FretmonkWeb.Navigation`
after Gallery. Gettext msgids added to `priv/gettext/default.pot`, `en` and `pt_BR`. The existing
`main_nav` already renders the selected state (`color.bg.selected` + accent border) and
`aria-current="page"`. The offline banner context stays `:general`.

**Rationale**: Reuses the single source of menu order (FR-001).

## R-12. Chart rendering and accessibility

**Decision**: Pure HEEx + CSS. Each of the seven day columns is a focusable element
(`tabindex="0"`, `role="listitem"` inside a `role="list"` with an accessible name) carrying
`aria-label="<Weekday>: <n> min"` and a CSS tooltip (`:hover`, `:focus-visible`) with the same
text. Bar heights are computed on the server (`max 140, min 4 if > 0`, proportional to the week's
max) and applied with an inline `style` height referencing token-based multipliers — the only
inline value is the computed pixel height, which is data, not a design value. A visually hidden
paragraph gives the text alternative "Minutes per day: Mon 45, Tue 50, …". Today: bold label
(weight 600, `text.primary`) plus the caption "Today is <weekday>". Values above bars only on the
max day and today. Transitions disabled under `prefers-reduced-motion`.

**Rationale**: Meets FR-004/FR-005/FR-016 and 03 §17 without a chart library; keyboard reach
without making each day a fake button.

**Alternatives considered**: An SVG chart — rejected: harder to focus per day; `title` attributes
only (design source) — rejected: not keyboard-reachable.

## R-13. Exercise rows in a stream

**Decision**: The rows are assigned once with `stream(:exercise_rows, rows, reset: true)` and a
separate `@rows_empty?` assign for the empty text, following AGENTS.md stream rules. Each row's
stream key is `"ex-" <> exercise_id` for an existing exercise and `"deleted-<n>"` (its position in
the sorted list) for a deleted one, so the DOM id never contains a user-supplied name.

**Rationale**: Unbounded per-user collection (all rows listed, no paging).

## R-14. Testing strategy

**Decision**:
- **ExUnit (DataCase)** `test/fretmonk/progress_test.exs`: totals, per-day, week boundary, deleted
  entries, incomplete sessions (never stored), two sessions on one date, isolation between users,
  renamed and deleted exercises, target selection (last block in week order, default fallback, no
  active plan), ordering, sample/empty detection, two zones (America/Sao_Paulo, Asia/Tokyo) with a
  near-midnight entry, and the same assertions under `SET TIME ZONE 'UTC'` and `'Pacific/Kiritimati'`
  on the test connection (SC-006). `test/fretmonk/progress/meter_test.exs`: every acceptance
  example (80→104/120 = 60, reached, below first, single entry, target ≤ first, first = last =
  target) and an exhaustive invariant check.
- **LiveView tests** `test/fretmonk_web/live/progress_live_test.exs` with
  `Phoenix.LiveViewTest.put_connect_params/2`: loading placeholder on dead render, populated,
  sample, no-tempo empty text, deleted row (no bar), reached row, progressbar attributes, menu
  `aria-current`, Practice today link, unknown zone fallback.
- **Vitest**: `assets/test/time_zone.test.ts` (connect params helper), 
  `assets/test/practice_render.test.ts` (summary link).
- **Playwright** `e2e/tests/progress.spec.ts`, `progress-layout.spec.ts`, plus a11y coverage in
  `e2e/tests/a11y.spec.ts`: menu → screen, summary link, `timezoneId` Asia/Tokyo vs
  America/Sao_Paulo with a pinned clock, keyboard focus on each day, no overflow at 320, 44-point
  targets, page-container alignment, axe scan.

**Rationale**: Constitution requires server domain tests, client tests and Playwright layout specs
for the measurable design-system checks; manual picture comparison goes under pre-merge manual
verification.
