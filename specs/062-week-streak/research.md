# Research: Practice week streak (062)

Every decision below resolves a point the spec leaves to the plan. No item in Technical Context was
left unresolved; the stack is fixed by the constitution (1.9.0) and by the code already
in the repository.

## R-01 Where the streak is computed

- **Decision**: one pure server module, `Fretmonk.Progress.Streak`, takes the sorted list of
  counted-week Mondays plus the current week's Monday and returns the figures (current, longest,
  last run, whether the current week counts, run ending last week). `Fretmonk.Progress.streak/2`
  runs one query and feeds it.
- **Rationale**: Principle II makes the server the source of truth for history. A pure function
  over a list is trivially unit-tested against the 12+ hand-computed histories of SC-003, with no
  database. Five years of history is at most ~261 Mondays, so walking the list in Elixir is free.
- **Alternatives considered**: a gaps-and-islands SQL query (`date - row_number()` grouping) —
  correct but harder to read and to test without the database; a stored streak column updated on
  each session — rejected by FR-020 (no new stored facts) and FR-014 (must reflect history with no
  backfill).

## R-02 Which week a session belongs to, and the zone

- **Decision**: use the stored `practice_sessions.date` (the device's local practice date, already
  recorded by the outbox fact) and map it to its Monday with `date - (extract(isodow from date) - 1)`.
  The current week comes from `Progress.resolve_week/3` (device zone and date from connect params,
  fallback `America/Sao_Paulo`), exactly as the week chart does.
- **Rationale**: FR-001 and the spec's assumptions require the same date, zone and boundaries as the
  Progress screen (specs 027/028). The date is a calendar `date`, so daylight saving and the
  server's clock play no part (FR-024, US3-5), and a session sent on Monday for Sunday keeps
  Sunday's date (FR-013). Consecutiveness is `Date.diff(next, prev) == 7` on Mondays (FR-024).
- **Alternatives considered**: ISO week numbers (`extract(week)`/`isoyear`) — rejected: 53-week
  years and year turns need special cases that the 7-day rule avoids.

## R-03 The query

- **Decision**:

  ```sql
  SELECT DISTINCT (s.date - (extract(isodow FROM s.date)::int - 1))::date AS monday
    FROM practice_sessions s
   WHERE s.user_id = $1 AND s.date <= $2   -- $2 = current week's Sunday
   ORDER BY monday
  ```

  plus the current week's practiced dates (`SELECT DISTINCT date … BETWEEN monday AND sunday`)
  for the days grid. Both use the existing index `practice_sessions_user_id_date_index`, run with
  `log: false` like the rest of the context.
- **Rationale**: FR-025 — sessions whose week is later than the current week are excluded by the
  `<= sunday` bound. Every completed session of every plan and device counts (`plan_id` is
  `nilify_all` on plan delete, so deleted plans keep their sessions — FR-022). No tier filter: the
  whole history is read (FR-015). SC-004 (5 years of daily sessions, < 2 s): ~1,800 rows scanned by
  index, ~261 rows returned — milliseconds; a performance test like
  `test/fretmonk/progress/performance_test.exs` asserts it.
- **Alternatives considered**: reusing `real_summary/2` for the days grid — rejected because that
  follows the *selected* week, while the streak block always describes now (FR-010).

## R-04 Progress screen integration

- **Decision**: `ProgressLive` loads the streak once per mount in `ensure_base/1`, against the base
  (current) week, into its own assign `streak`, with its own `rescue` that sets
  `streak_failed?: true`. Week navigation never reloads it. A new function component
  `<.week_streak>` in `FretmonkWeb.ProgressComponents` renders it above the stats tiles.
- **Rationale**: FR-010 (describes now, unchanged by week controls, US2-6), FR-021 (a streak failure
  leaves the rest of the screen working, with a short message). Loading in `ensure_base/1` matches
  how `has_data?`/`earliest_monday` are already resolved once.
- **Alternatives considered**: a LiveComponent — AGENTS.md says avoid unless needed; an async
  `assign_async` — unnecessary at this cost, and it would add a loading state to test.

## R-05 Streak on the session summary (client)

- **Decision**: the summary is drawn on the device by the `PracticeEngine` hook (`render.ts`
  `renderSummary`). The server sends a **streak snapshot** (see data-model.md § 2) inside the
  existing `load` reply of `PracticeLive` (added in `opening_reply`, leaving `Practice.open/3` unchanged), computed for the
  week of the device date the hook sent. The engine stores the snapshot per account in IndexedDB
  and projects the summary figures with a pure client module `assets/js/practice/streak.ts`
  (`projectStreak(snapshot, today, localDates)`) that implements FR-012's three cases. When the
  outbox confirms the `session_completed` fact and the socket is connected, the hook pushes a new
  `streak` event; the reply is a fresh snapshot, which replaces the stored one and redraws the
  summary's streak part in place.
- **Rationale**: Principle I — the summary must appear offline and count the session; Principle II —
  the server stays the source of truth and the device never guesses other devices' sessions
  (FR-012). FR-023 — once the session reaches the server, the summary shows server figures, equal
  to Progress. The snapshot is computed at `load` time, before this session existed, so the client
  projection is always "server figures + the session just finished", online or not.
- **Alternatives considered**: returning the streak in the `POST /practice/facts` reply — rejected:
  the controller is shared by every fact kind and is idempotent; mixing a read model into it widens
  its contract. Computing on the client from raw history — rejected: the device would need the whole
  session history (Principle II, privacy of the cache).

## R-06 Device storage of the snapshot

- **Decision**: a new IndexedDB object store `streaks` in the existing `guitar-ritual` database
  (`DB_VERSION` 1 → 2, store created in `onupgradeneeded` when missing), keyed by `owner_id`; the
  in-memory fallback of `store.ts` keeps it for the page's life. The value is the snapshot only (no
  names, no exercise data). `PracticeStore.removeOwner/1` (both the IndexedDB and the memory
  implementation) also deletes the owner's `streaks` row, so every existing purge path (account
  deletion in `account_delete.ts`, owner change in `outbox.ts`) clears it, and the future sign-out
  cleanup of wave 011 inherits it.
- **Rationale**: the constitution names IndexedDB for device practice data, separated by account.
  Keeping the snapshot per account prevents one account's figures appearing for another on a
  shared browser.
- **Alternatives considered**: `localStorage` — simpler, but not covered by the sign-out cleanup of
  account data and not the documented device store.

## R-07 Local sessions of this week when the snapshot is from last week

- **Decision**: in FR-012's "previous week" case, the days grid shows today plus the dates of the
  `session_completed` facts this device holds in the outbox (pending) for the current week. Days
  of sessions already confirmed from this device are not tracked separately.
- **Rationale**: a snapshot from last week means the device has not loaded the practice screen
  online this week, so every session it finished this week is either pending in the outbox or was
  confirmed during a connection in which a fresh snapshot replaced the old one. The outbox is the
  complete local record; no new local fact is stored.
- **Alternatives considered**: a separate local log of finished dates — rejected as redundant state.

## R-08 Texts, plurals and tone

- **Decision**: server strings in Gettext (`priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`, with
  `ngettext` for weeks), client strings in `assets/js/i18n/locales/{en-US,pt-BR}.json` with `tn`.
  Keys under `progress.streak.*` and `practice.summary.streak.*` (contract ui-streak.md lists them).
  A unit test (ExUnit) and a Vitest test scan both catalogs' streak entries for the banned words of
  the clarifications (en: lost, lose, broken, break, failed, fail, reset, behind, risk; pt: perdeu,
  perdida, quebrou, quebrada, falhou, zerou, zerada, atrasado, risco) — SC-006.
- **Rationale**: Principle V; existing catalogs and helpers; the scan makes SC-006 automatic.
- **Alternatives considered**: a shared JSON catalog for both sides — no such mechanism exists.

## R-09 Visual composition

- **Decision**: a new domain component "Week streak" (03-domain-components.md § 31) built from the
  Card (02 § 5), Stat (02 § 10) and Small marks (02 § 11). Two stats ("Weeks in a row", "Longest
  streak"), a status line (keep note / ended statement / invitation), and a seven-cell row of day
  marks: practiced = filled check mark shape + text, today = outlined ring + "today" text, other =
  neutral dot. No danger or warning token; tokens only. The same component (client rendering) sits
  in the session summary between the summary line and the tempo lines, in the `compact` density.
  `progress.png` and `session.png` have no streak: the composition and the deviation are recorded
  in `06-screens.md` rows "Progress" and "Practice session".
- **Rationale**: Principle VIII — build from documented components; new component documented in the
  same PR; Principle V — state by shape and text, never color alone.
- **Alternatives considered**: reusing the minutes chart (03 § 17) as the days grid — rejected: it
  encodes minutes, and the streak must not (FR-022), and it follows the selected week.

## R-10 Tests

- **Decision**: ExUnit for `Streak` (pure, ≥ 12 histories: weekends only, gaps, year turn
  2026→2027, a 53-week ISO year (2026 has 53 ISO weeks), 100+ weeks, older longer run, future-week
  session, current week not counted on Monday/Wednesday, first session ever), for
  `Progress.streak/2` (DB, zone, Free account with history beyond 4 weeks, deleted plan), for the
  LiveView (states, week navigation leaves the block unchanged, failure message), for `PracticeLive`
  `load`/`streak` replies. Vitest for `streak.ts` (FR-012 cases) and the catalog scan. Playwright:
  `progress-streak.spec.ts` (plans group via the `progress.*` pattern) and
  `practice-streak-summary.spec.ts` (practice group via `practice-.*`), run with `test:only`. A new
  test-only route `POST /__test__/practice/sessions/seed` seeds completed sessions on given dates.
- **Rationale**: constitution quality gates; the groups' patterns already place both files; each
  group gains < 20 tests, far below the 400-test limit.
- **Alternatives considered**: seeding sessions by clicking through practice for every week — too
  slow for 6+ weeks of history.

## R-11 What is not built

- No measurement event (FR-020), no tier check (FR-015, the tier module gains nothing), no new
  route, no export field, no backfill migration (FR-014). Data export and account deletion are
  untouched: the streak is derived.
