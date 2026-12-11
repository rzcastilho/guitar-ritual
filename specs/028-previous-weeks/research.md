# Research: Previous Weeks on the Progress Screen

Phase 0 of [plan.md](plan.md). Every decision below was taken from the spec's clarifications, the
constitution and the code shipped by 027-progress-screen (`lib/fretmonk/progress.ex`,
`lib/fretmonk_web/live/progress_live.ex`, `lib/fretmonk_web/components/progress_components.ex`).
No item is left as NEEDS CLARIFICATION.

## R-01 Where the selected week lives: URL param read in `handle_params/3`

- **Decision**: `ProgressLive` gains `handle_params/3`. The connected mount resolves the *base
  week* (zone + device today + current Monday) once from connect params, as today, and stores it
  together with the user's earliest Monday. `handle_params/3` reads `params["week"]`, normalizes it
  (R-03) and loads that week. The dead render still shows only the loading placeholder.
- **Rationale**: FR-013 requires back/forward, reload and sharing to return to the same week; a
  LiveView patch updates the URL and adds a history entry without remounting, and browser
  back/forward trigger `handle_params/3` again. Connect params are only sent on join, so the zone
  and today must be kept in assigns for later patches.
- **Alternatives considered**: keeping the week only in assigns (fails FR-013); a separate route
  `/progress/weeks/:monday` (two routes for one screen, and the spec fixes `?week=`).

## R-02 Previous/next are server events, not precomputed links

- **Decision**: the controls are `<button type="button" phx-click="previous_week">` /
  `"next_week"`. The server keeps `requested_monday` (the last week asked for); each event steps one
  week from it, clamps to `[earliest_monday, current_monday]`, sets `requested_monday` and calls
  `push_patch(to: path)` (normal history entry). The current week patches to `/progress`.
- **Rationale**: the spec requires "presses are applied in order, each one step from the week last
  requested". A LiveView process handles events one at a time, in arrival order, so two fast presses
  produce W-1 then W-2. A `<.link patch>` with an href computed from the last *render* would send
  the same target twice if pressed before the re-render. A server-side `push_patch` runs
  `handle_params/3` in the same process before the reply, so label, totals, chart and empty message
  are assigned together and sent in one diff (FR-014): the old week's numbers never sit under the
  new label.
- **Alternatives considered**: `<.link patch>` (race described above); `start_async` loading with
  a spinner (unneeded: one week's queries take milliseconds, R-08, and async adds a window where
  label and numbers disagree).

## R-03 Normalizing the `week` parameter

- **Decision**: a pure function `Progress.normalize_week(param, base_week, earliest_monday)`
  returns `{monday, canonical?}`:
  - absent → current Monday, canonical;
  - not a valid ISO date (`Date.from_iso8601/1` error) → current Monday, not canonical;
  - valid date → its Monday (`Date.beginning_of_week/1`, Monday default), clamped to
    `[earliest_monday, current_monday]`;
  - canonical only when the param equals `Date.to_iso8601(monday)` and `monday` is not the
    current Monday (current week's canonical address is `/progress`).
  When not canonical, `handle_params/3` loads the normalized week and issues
  `push_patch(to: canonical_path, replace: true)`, which rewrites the address without a new history
  entry and without an error message.
- **Rationale**: matches FR-013 exactly; replace avoids a history entry the user never asked for.
- **Alternatives considered**: flash error on bad input (spec says no error); redirect with
  `push_navigate` (remounts and re-requests connect params needlessly).

## R-04 Earliest reachable week

- **Decision**: `Progress.earliest_monday(scope, base_week)` returns the Monday of the earliest of:
  the user's `inserted_at` converted to the zone, `min(practice_sessions.date)`, and
  `min(practice_tempo_entries.logged_at)` (non-deleted) converted to the zone — all in one SQL
  statement, conversion done in PostgreSQL as in 027 R-04. Never later than the current Monday
  (clock skew). Computed once on the connected mount (and recomputed on a retry mount).
- **Rationale**: FR-003 and the clarification. `min()` on `practice_sessions (user_id, date)` and
  `practice_tempo_entries (user_id, logged_at)` is an index-ordered lookup.
- **Alternatives considered**: sign-up week only (would make pre-sign-up data unreachable, which
  the edge cases forbid); recomputing per navigation (extra query, no benefit — new data can only
  be later than the earliest week).

## R-05 Past-week summary and "today"

- **Decision**: `Progress.week_for(base_week, monday)` builds the same `week()` map for any Monday
  with `current?: monday == base_week.monday`; for past weeks `today_weekday` is `nil`. `build_days`
  marks `today?` only when `today_weekday` matches, so past weeks mark no day and the max-day value
  rule (`value == week_max`) still applies. The summary gains `current?` and `empty?`
  (`mode == :real` and sessions = tempos = 0; minutes are 0 whenever sessions are 0).
- **Rationale**: FR-004/FR-006/FR-008 reuse the exact counting rules; only the "today" input
  changes.

## R-06 Range-bounded tempo count

- **Decision**: replace the `count_tempos` predicate that wraps `logged_at` in
  `AT TIME ZONE` (not index-usable) by a half-open UTC range computed in PostgreSQL:
  `logged_at >= ((monday::timestamp) AT TIME ZONE zone) AND logged_at < (((sunday + 1)::timestamp) AT TIME ZONE zone)`
  (both bounds as `timestamptz` → compared against the `utc_datetime_usec` column via
  `AT TIME ZONE 'UTC'`). Sessions already filter `date BETWEEN monday AND sunday`.
- **Rationale**: FR-012 "computed over the selected week's range only"; the
  `(user_id, logged_at)` index then serves the count. DST-safe because PostgreSQL resolves local
  midnight to the correct instant for each bound.
- **Alternatives considered**: keep the expression (correct but scans all of the user's entries;
  fine at today's volume, but the spec asks for the range); an expression index on the local date
  (zone is per request, so not indexable).

## R-07 Week label formatting from catalogs

- **Decision**: a pure web-layer module `FretmonkWeb.WeekLabel` with `visible(monday, today)` and
  `accessible(monday, today)`. It picks one of four patterns — same month, cross month, same month
  with year, cross month with years — and fills them with month names from Gettext msgids
  `progress.month.short.1..12` and `progress.month.long.1..12`. Year shown when either end's year
  differs from `today.year` (device zone's today). Patterns are whole-sentence msgids with
  interpolation, so PT ("24 – 30 de nov.") and EN ("Nov 24 – 30") differ only in catalogs.
- **Rationale**: C-§V (no OS month names, a third language = new texts only); exact formats from
  the clarification. No CLDR dependency (`ex_cldr`) for 24 strings.
- **Alternatives considered**: `Calendar.strftime` (English month names only); client-side
  `Intl.DateTimeFormat` (OS-provided names, forbidden by the clarification; server rendered screen).

## R-08 Performance budget (FR-012, SC-001)

- **Decision**: per navigation, the server runs: existence check (already there), sessions
  per-day aggregate (one week), tempo count (one week range, R-06), and the all-time exercise rows
  (unchanged query, one pass over the user's entries grouped by exercise). Exercise rows are not
  re-streamed on week changes (R-09). An ExUnit test tagged `:performance` seeds one user with five
  years of daily sessions (≈1 826) and 5 tempo entries/day over 20 exercises (≈9 130) with bulk
  `Repo.insert_all`, then times `week_summary/2 + exercise_rows/1` for the current week, a week
  ≈2.5 years back and the earliest week; each must be `< 2_000` ms
  (`:timer.tc`). The test runs in the default suite (seeding is a few `insert_all` batches).
- **Seed window**: the tempo table has the check constraint
  `practice_tempo_entries_logged_at_floor` (`logged_at >= 2026-01-01`). The test therefore seeds
  the five years 2026-01-05 … 2031-01-04 and builds the base week map directly (today =
  2031-01-01) instead of going through `resolve_week/3` (whose device-today is bounded by the real
  date window). The constraint rejects implausible clocks; it removes nothing and is not a
  retention rule, so it does not conflict with FR-011.
- **Alternatives considered**: dropping the floor constraint (a schema change unrelated to the
  feature that weakens an integrity guard); a Playwright timing test (flaky; the browser adds
  nothing to the server budget).

## R-09 Exercise rows stay all-time and load once

- **Decision**: rows are streamed on the first successful load of the mount and not touched by
  week changes; if they have not been loaded yet (first load failed), the next successful load
  streams them. `exercise_rows/1` is unchanged.
- **Rationale**: FR-009/US3 — identical rows on every week, and no extra work per navigation.

## R-10 Load failure

- **Decision**: `load_week/2` rescues `DBConnection.ConnectionError` and `Postgrex.Error` as today,
  assigns `week` (so the bar keeps the requested label and working controls), `summary: nil` and
  `load_failed?: true`. The retry link navigates to `canonical_path(week)` (`/progress` or
  `/progress?week=…`). A successful load clears `load_failed?`. Already-loaded exercise rows stay.
  If the earliest-week query fails on mount, the failed state is shown with no week bar (no bounds
  are known), retry to the requested address.
- **Rationale**: FR-014 and C-§I (say what happened and what to do, never zeros as data).

## R-11 Control semantics: `aria-disabled`, not `disabled`

- **Decision**: unavailable controls render `aria-disabled="true"` (still focusable, in place);
  the event handlers ignore steps outside the bounds. Visual dimming plus the chevron remains, and
  the disabled state is announced by AT, so color is not the only cue. Buttons reuse
  `.icon-button-circular-outline` (44-point, tokens) with `<.icon name="hero-chevron-left">` /
  `hero-chevron-right` and accessible names from `progress.week.previous` / `progress.week.next`.
- **Rationale**: a native `disabled` button loses focus when the user reaches the earliest or
  current week by keyboard, dropping focus to `<body>` (WCAG 2.4.3 focus order); `aria-disabled`
  keeps focus on the control and still announces "unavailable".
- **Alternatives considered**: `disabled` attribute (focus loss); hiding the control (moves the
  others; forbidden by US1-4).

## R-12 Announcing the label

- **Decision**: the label is `<p id="progress-week-label" aria-live="polite" aria-atomic="true">`
  containing the visible text in an `aria-hidden` span and the accessible full-range sentence in a
  `.progress-sr-only` span. Only the text changes on navigation, so screen readers announce the
  new range once.
- **Rationale**: FR-005/SC-007 (polite live region, full month names spoken).

## R-13 Sample mode and the `week` parameter

- **Decision**: when `has_data?/1` is false the sample week is shown, the week bar is not
  rendered, the earliest-week query is skipped, and `?week=` is ignored (the address is left as is,
  no rewrite).
- **Rationale**: FR-010/FR-013 ("with no data ever, the parameter is ignored"). Leaving the address
  untouched is the literal reading of "ignored"; rewriting it was rejected as an action the spec
  does not ask for.

## R-14 Retention (FR-011)

- **Decision**: no code change; the feature adds no deleting job, query limit or date floor. A
  context test asserts that sessions and tempo entries near the five-year mark are counted in
  their week and in the exercise rows, and that the configured Oban cron jobs
  (`PruneSessions` → user sessions, `PruneChanges` → plan changes, `PruneDayStates` → day states)
  never touch `practice_sessions` or `practice_tempo_entries` (asserted by running each worker
  and checking counts).
- **Rationale**: verified in the codebase: only soft deletion by the user exists for tempo
  entries; completed sessions are immutable; FKs delete history only when the user account is
  deleted (`on_delete: :delete_all`).

## R-15 Texts that change on past weeks

- **Decision**: new msgids, PT and EN, whole sentences:
  `progress.stat.minutes.label_past` (Minutes / Minutos), `progress.stat.sessions.note_past` and
  `progress.stat.tempos.note_past` (in the week shown / na semana exibida),
  `progress.chart.subtitle_past`, `progress.chart.hint` (caption without weekday),
  `progress.empty.current`, `progress.empty.past`, `progress.week.nav` (landmark name),
  `progress.week.previous`, `progress.week.next`, four visible and four accessible label patterns,
  and 24 month names. Existing msgids are unchanged.
- **Rationale**: C-§V; FR-006/FR-008/FR-016.

## R-16 Testing strategy

- **ExUnit (context)**: `normalize_week/3` table tests; `earliest_monday/2` (sign-up only, older
  session, older tempo entry, deleted entry ignored, zone shifts); `week_for/2`; summaries of
  three distinct weeks (SC-002); Sunday 23:30 entry by zone (US1-7); empty week; tempo-only week;
  five-year performance test (R-08); retention test (R-14); owner isolation (FR-015).
- **ExUnit (web)**: `WeekLabel` in PT and EN for same month, cross month, other-year same month,
  cross year (SC-008). `ProgressLive` with LiveViewTest: prev/next events, disabled states,
  param normalization and `replace` rewrite (`assert_patch`), rows identical across three weeks
  (SC-006), empty message, sample mode with `?week=`, load failure keeps label + retry href.
- **Playwright**: keyboard-only back/forward with label announced (live region text changes),
  browser back/forward and reload keep the week, axe on a past and an empty week, layout spec at
  320 px for the week bar (no overflow, 44-point targets, alignment).
- **Vitest**: none needed — no TypeScript change.
