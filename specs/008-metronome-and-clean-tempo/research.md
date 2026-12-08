# Research: Metronome and Clean Tempo (008)

Phase 0 decisions. Each entry is **Decision / Rationale / Alternatives considered**. Every open
question of the Technical Context is resolved here of [plan.md](./plan.md). The baseline is what
006 (practice session, outbox, chime) and 007 (clip player) delivered in this repository.

## R-01 — Where the clean tempo log lives on the server

**Decision**: A new table `practice_tempo_entries` and schema `GuitarRitual.Practice.TempoEntry`
inside the existing `GuitarRitual.Practice` context (practice-session component). New context
functions: `tempo_entries_for_opening/3` (read for `load`/`load_day`), facts `tempo_logged` and
`tempo_deleted` handled by the existing `Practice.record_fact/2`, `detach_exercise_entries/2`
called by `Exercises.delete_exercise/2`, plus a test-only listing.

**Rationale**: The log is a durable practice fact (constitution Principle I lists "tempo logged");
it is produced during the session and travels through the same outbox and endpoint as 006 facts.
The Progress screen (later wave) will read the same table, so it belongs to the practice context,
not to `Exercises` (whose rows can be deleted while entries must survive, FR-021).

**Alternatives considered**: A separate `TempoLog` context — one more module boundary for one
table with no independent lifecycle. Storing entries inside `practice_day_states` jsonb —
entries are per exercise across days, not per day, and must survive day-state pruning (006 R-17).

## R-02 — Identity and idempotency of entries (FR-015, FR-019, SC-004)

**Decision**: The entry's primary key is the UUID created on the device when "Log clean tempo" is
accepted (`crypto.randomUUID()`). `tempo_logged` inserts with `ON CONFLICT (id) DO NOTHING`;
`tempo_deleted` carries the full entry and does an upsert that sets `deleted_at` (soft delete):
`INSERT … ON CONFLICT (id) DO UPDATE SET deleted_at = COALESCE(t.deleted_at, EXCLUDED.deleted_at)
WHERE t.user_id = EXCLUDED.user_id`. `tempo_logged` answers `ok` when a row changed and
`duplicate` otherwise; `tempo_deleted` always answers `ok` (unknown, own active, own already
deleted or another user's id), so the reply never reveals whether a foreign entry exists.

**Rationale**: Log and delete commute: a resend, an interrupted send whose first attempt landed
late, a second tab's copy, or a delete arriving before its log all converge to the same row, and a
log can never resurrect a deleted entry because a deleted row already exists (tombstone). One
statement per fact, no row locks needed. The `WHERE user_id` guard makes a delete of another user's
id a no-op that answers exactly like an unknown or already-deleted entry (FR-022).

**Alternatives considered**: Hard delete — a late duplicate `tempo_logged` (10 s client timeout
while the first request was still in flight) would recreate the entry. A separate tombstone table —
two tables for one fact type. Server-generated ids — would need a request/response mapping and break
offline creation.

**Retention**: Soft-deleted rows are kept (a few bytes each; at the target scale tens of thousands
of rows at most). Pruning them would reopen the resurrection window and is not needed for size.

## R-03 — Exercise name kept after deletion (FR-021, DM-11, DR-3)

**Decision**: Each entry stores `exercise_name` (the name the device sent). `exercise_id` is a
nullable FK with `ON DELETE SET NULL`. `Exercises.delete_exercise/2` runs in a transaction that first
calls `Practice.detach_exercise_entries(scope, exercise_id)`, which sets `exercise_name` to the
exercise's current name for that user's entries, then deletes the exercise (blocks cascade as in
005; the FK nilifies the entries' link). Reads show `COALESCE(e.name, t.exercise_name)`, so live
exercises always show their current name.

**Rationale**: Renames between logging and deletion are handled without updating entries on every
rename; the frozen name is exactly "the name it had at deletion". A transaction keeps freeze and
delete atomic.

**Alternatives considered**: A PostgreSQL `BEFORE DELETE` trigger — covers every path but hides
domain logic in SQL, untested by ExUnit conventions of the repo. Updating names on every rename —
more writes and a second coupling point.

## R-04 — Late or foreign exercise references (FR-021, FR-022)

**Decision**: When a `tempo_logged` (or `tempo_deleted` tombstone) arrives, `exercise_id` is linked
only if that exercise exists **and** belongs to the scope. Otherwise (deleted meanwhile, never
existed, or another user's) the entry is stored **unlinked** under the sender's own account with the
name it carried. The reply is the same `200` in all three cases.

**Rationale**: FR-021 requires a pending log for an exercise deleted in the meantime to be stored
unlinked with its carried name; FR-022 requires a foreign reference to be handled "with the same
outcome as missing data". The server cannot (and must not reveal whether it can) tell a deleted
exercise from another user's, so both get the missing-data outcome: the foreign link is refused,
no foreign row is read or changed, and the stored row is visible only to its sender and appears in
no block. Malformed facts (bad tempo, time window, name, UUIDs) are `422` and dropped from the
queue as in 006.

**Alternatives considered**: `422` for foreign ids — indistinguishable from a deleted exercise
without keeping exercise tombstones, so it would also reject the FR-021 late log. Recorded in
plan Complexity Tracking as a headless interpretation.

## R-05 — Validation window of `logged_at` and tempo (FR-015)

**Decision**: `Fact.decode/1` accepts `entry.logged_at` as ISO-8601 with offset, normalized to UTC
microseconds, `>= 2026-01-01T00:00:00Z` and `<= now + 24 h` (server clock via the existing
`GuitarRitual.Clock`); `bpm` integer in `40..240`; `exercise_name` 1–100 codepoints after trim
(same limit as exercises); `entry.id` and `exercise_id` UUIDs. A DB check constraint repeats tempo
range and date floor.

**Rationale**: Mirrors the spec's server-side rule; the device time is the fact time (clarification),
so offline logs keep their real time.

**Alternatives considered**: Server receive time — wrong for offline logs and breaks "logged that
day". No future bound — a bad device clock could pin the "last clean tempo" forever.

## R-06 — What `load`/`load_day` return for the log (FR-010, FR-016, FR-017, FR-020)

**Decision**: Blocks gain `start_bpm` and `target_bpm` (from `plan_blocks`). Replies gain
`tempo_entries`: the union of (a) every non-deleted entry of the scope whose `exercise_id` is one of
the returned blocks' exercises, and (b) every non-deleted entry of the scope with `logged_at` in
`[date − 1 day, date + 2 days)` UTC (any exercise, linked or not). Each item:
`{id, exercise_id | null, exercise_name, bpm, logged_at}` ordered by `logged_at, inserted_at`.
The client selects (a) per exercise for the list/last tempo, and filters (b) to the session date in
the user's zone for the summary.

**Rationale**: The server does not know the browser's zone; 006 fixed "session date in the user's
zone" on the client (`time_zone.ts`). A ±1-day UTC window always covers the local day for any zone
(UTC−12…UTC+14). One query with `OR`, indexes on `(user_id, exercise_id, logged_at)` and
`(user_id, logged_at)`.

**Alternatives considered**: Send the zone to the server — duplicates the 006 zone rule in Elixir
and needs a tz database dependency (006 R-03 rejected it). Separate `history` event on focus —
violates 007's "no request on focus change" and fails offline.

**Payload bound**: No cap on per-exercise history in this feature (FR-017 lists all entries). At
realistic use (a few entries per exercise per practice day) a year of history is a few hundred
items per exercise, ~60 bytes each. Long-range views are the Progress feature's concern.

## R-07 — Metronome scheduling on the audio clock (FR-005, FR-007, FR-008, Principle III)

**Decision**: `assets/js/practice/metronome.ts` — a look-ahead scheduler (the "two clocks" pattern):
a driver loop (`setTimeout` every 25 ms) only *decides when to schedule*; every click is an
`OscillatorNode` started with `start(when)` on the `AudioContext` clock. Beat `n` of the current
run is at `anchor + n × 60/bpm` computed from the integer index (never by accumulating floats), so
drift is zero by construction. A tempo change re-anchors at the next not-yet-sounded beat:
`anchor' = t_next, n' = 0`, cancels (`stop(0)` + disconnect) nodes scheduled after `t_next`, and
schedules from there. Time-signature changes are stored as pending and applied when the beat index
reaches the next measure start.

Horizon: 0.12 s while `document.visibilityState === "visible"`, **75 s while hidden**. On
`visibilitychange` to visible the scheduler cancels nodes beyond the short horizon and continues on
the same grid.

**Rationale**: Principle III and the stack table forbid timing clicks with timers; scheduling on the
audio clock gives sample-accurate spacing. Hidden tabs throttle timers to ≥ 1 s (Firefox, Safari)
and Chrome's intensive throttling aligns chained timers to 1 minute after 5 min hidden for pages not
audibly playing — which a metronome muted during a video can be. A 75 s horizon covers the worst
case; tempo, time signature and block cannot change while the tab is hidden (no interaction), and
muting acts on a gain node, not on scheduled clicks (R-09). At 240 bpm, 75 s is 300 tiny nodes.

**Alternatives considered**: A Web Worker ticker — needs a second bundle or a `blob:` worker (the
project ships only `app.js`; CSP/bundle complexity). An AudioWorklet clock — also a separate module
file. `setInterval` clicks — forbidden and inaccurate.

## R-08 — Audio context sharing and unlock (FR-012, EC-4.11)

**Decision**: Extract a tiny `assets/js/practice/audio.ts` that owns one lazily created
`AudioContext` for the practice screen, shared by `Chime` (006) and `Metronome`. The metronome's
"turn on" click handler calls `audio.unlock()` (create + `resume()` inside the gesture). If the
context is not `running` within 1 s of the press, the metronome stays on, switches its beat source
to a visual clock (`performance.now()` + `requestAnimationFrame`) so the indicator keeps beating,
and the engine shows `practice.metronome.sound_blocked` in `#practice-alert`-style polite region
`#metronome-sound-message`. Pressing "turn on" again (after off) retries the unlock. A later
`statechange` to `running` re-anchors the grid on the audio clock at the next beat and clears the
message.

**Rationale**: Browsers allow one context per gesture; two contexts double the unlock problem and
the output latency estimation. The visual clock satisfies "indicator keeps running" without sound.

**Alternatives considered**: Separate contexts per tool — two unlocks, inconsistent latency.
Error code or modal — forbidden by Principle I wording.

## R-09 — Mute while a clip plays (FR-013, SC-006)

**Decision**: Clicks pass through a `GainNode` (`clickBus`). `Metronome.setMuted(reason, on)` keeps a
set of reasons; the bus gain is set with `setValueAtTime(0|1, ctx.currentTime)` when the set
becomes non-empty/empty. The engine subscribes to the 007 `ClipController.onChange` through
`Material` and calls `setMuted("video", status === "playing")` only when the preference is on and
the focus block has the metronome. Block change or material teardown clears the reason. The
schedule and indicator never change.

Preference: `localStorage["guitar-ritual:metronome:mute-video:<owner_id>"] = "1" | "0"`, owner from
`session_owner.ts`; default off; a storage failure keeps the in-memory value for the open screen.

**Rationale**: Gain automation takes effect within one render quantum (~3 ms), far under 1 s, and
resuming is phase-exact because the grid was never stopped. 007's controller already reports
`playing` only after real playback (not `cued`, `buffering`-before-first-play or failed).

**Alternatives considered**: Stopping/starting the scheduler — loses the grid. Storing the
preference on the server — the spec puts it on the device (Key Entities).

## R-10 — Indicator synchronization ≤ 20 ms (FR-009, SC-003)

**Decision**: The scheduler pushes `{time, beatIndex, beatsInMeasure}` into a queue. A
`requestAnimationFrame` loop maps audio time to the presentation clock with
`ctx.getOutputTimestamp()` (fallback `currentTime − outputLatency`), and lights mark `i` when the
output time reaches `time`. One frame is ≤ 16.7 ms at 60 Hz; the latency compensation removes the
device output delay. The live text "beat n of m" is in a non-live element read on focus
(`aria-describedby`), so beats are not announced. Reduced motion (`prefers-reduced-motion`) swaps the
pulse animation for a plain state change (fill + size), which is the only visual change anyway.

**Rationale**: Visual and audible events share the audio clock; rAF is the right cadence for paint.

**Alternatives considered**: Updating the DOM from the scheduler loop — runs up to 120 ms early.
`setTimeout(time − now)` per beat — jittery and throttled.

## R-11 — Tap tempo (FR-003)

**Decision**: Pure function module `assets/js/practice/tempo.ts`: `tap(state, nowMs)` keeps the
current sequence's timestamps (`performance.now()`), resets when the gap since the previous tap is
> 2000 ms (that tap starts the new sequence and changes nothing), otherwise computes
`round_half_up(60000 / mean(last ≤ 4 intervals))` clamped to 40–240. Also `step(bpm, delta)`
(clamp, ±1/±5) and `clampBpm`.

**Rationale**: Conventional tap tempo, deterministic and unit-testable with synthetic timestamps.
`Math.round` is half-up for positive numbers.

**Alternatives considered**: Median of intervals — more robust to outliers but differs from the
spec's "mean".

## R-12 — Tempo origin rule and screen-level metronome state (FR-010, FR-011, US2)

**Decision**: Pure functions in `assets/js/practice/tempo_log.ts`:
`lastCleanTempo(entries, exerciseId)` → the non-deleted entry with max `(logged_at, localSeq)`
(local insertion counter breaks ties for entries logged on this device); `openingTempo(block,
entries)` → `{bpm, origin: "last" | "start", date?}`. The engine calls it on every focus change
(including the first and returns), never while a block stays focused. Screen-level state in the
engine: `{on, signature}`; `on` starts `false`, becomes `false` when focus moves to a block without
`metronome` in `tools`, and is kept when moving between metronome blocks (the scheduler re-anchors
on the new tempo, R-07).

**Rationale**: Encodes the clarifications literally; keeping them pure makes the US2 scenarios
Vitest-testable without DOM.

**Alternatives considered**: Saving per-block metronome state — the spec says on/off is a property
of the open screen.

## R-13 — Client log model, pending facts and withdrawal (FR-015, FR-018, FR-019, US5)

**Decision**: `TempoLog` (in `tempo_log.ts`) holds the entries map for the open screen, seeded from
the `load` reply and then merged with the outbox: pending `tempo_logged` facts of the current owner
are added (marked pending), pending `tempo_deleted` remove their entry. New facts:

- `tempo_logged` `{id, kind, date, weekday, plan_id, entry: {id, exercise_id, exercise_name, bpm, logged_at}}`
- `tempo_deleted` same shape (the entry as last known).

Double tap: the engine accepts "Log clean tempo" only if ≥ 1000 ms (`performance.now()`) passed
since the previous accepted press in this tab.

Delete: the UI removes the entry at once; then `Outbox.withdraw(entryId)` runs under the same Web
Lock used by the sender (`guitar-ritual-outbox`): if an unsent `tempo_logged` for that entry is in
the queue it is removed and nothing else is queued (never reaches the server); otherwise a
`tempo_deleted` is enqueued. Without Web Locks the method uses the in-tab `serial` queue and
skips withdrawal of the in-flight fact (it enqueues a delete instead), which stays correct thanks
to R-02. `tempo_*` facts are never coalesced.

Pending markers: an entry is pending while any outbox fact references its id; the outbox `change`
event re-renders markers; "Saved" announcement reuses 006's.

**Rationale**: Taking the sender's lock guarantees the log is not in flight in another tab while
being withdrawn; without that guarantee the fallback is still safe (delete after log). Shared
IndexedDB queue gives cross-tab ordering for free.

**Alternatives considered**: Always sending log then delete — wastes requests and contradicts
"withdrawn locally and never reaches the server". BroadcastChannel live sync between tabs — the
spec says other tabs' changes appear on reopen/reload.

## R-14 — Summary line (FR-020)

**Decision**: The 006 summary view gains `#practice-summary-tempos`: entries from `TempoLog` (all
exercises, including `tempo_entries` window items for exercises not in today's blocks and unlinked
ones) whose `localDateFor(logged_at, zone).date` equals the session date (006 rule), oldest first,
each "‹exercise name› — ‹bpm› bpm" plus "(pending)" text when pending, preceded by a pluralized count
(`tn("practice.summary.tempos", n)`); `practice.summary.no_tempos` when empty. It re-renders on
every log/delete while shown.

**Rationale**: Uses the same date function as the session, so "after midnight" entries in a
session started the day before fall on their own date and are excluded.

**Alternatives considered**: A server query by date — needs the zone on the server (R-06).

## R-15 — Accessibility and i18n of the metronome area (FR-023, FR-024, Principle V)

**Decision**: Controls are native `<button>`s (≥ 44 × 44 px) with `aria-pressed` for on/off and
mute switch (`role="switch"` + `aria-checked` for the mute option), a `<fieldset>` of radio
buttons for 2/4, 3/4, 4/4, 6/8, step buttons with accessible names ("Decrease tempo by 5"),
`aria-disabled` + clamp at limits, tempo output as `<output aria-live="off">` with the value
announced via the 006 polite region only on user-initiated changes (debounced 500 ms). Indicator:
`<ol>` of marks, current mark filled + larger ring and `aria-current="step"`, first mark larger
shape; no color-only state. Entry list: `<ol>` with a delete button per entry whose accessible name
includes tempo and date; focus moves per FR-018. All strings in Gettext (`.pot`, `pt_BR`, `en`) and
both client catalogs (`pt-BR.json`, `en.json`), dates via `Intl.DateTimeFormat` in the UI locale,
plurals via `Intl.PluralRules` (`tn`).

**Rationale**: Matches the 006 patterns (polite region, `aria-pressed`, axe in Playwright).

**Alternatives considered**: Custom slider for tempo — harder to make accessible and not in spec.

## R-16 — Verification of Principle III limits (FR-008, FR-009, SC-001, SC-003, SC-006)

**Decision**:
1. **Vitest, simulated audio clock** (`assets/test/practice_metronome.test.ts`): a fake
   `AudioContext` whose `currentTime` is advanced by the test, and a fake driver/visibility; record
   every `start(when)`. For 40, 120 and 240 bpm over 600 s, with driver ticks jittered 0–40 ms, a
   hidden period with driver gaps up to 60 s, and a mute/unmute in between: assert every interval
   is within 5 ms of `60/bpm`, the last click is within one interval of `anchor + n·60/bpm`
   (i.e. drift < one click — in practice 0), no click is missing or duplicated, tempo/signature
   changes apply at the next click/measure, and mute never shifts times.
2. **Playwright, real Chromium** (`e2e/tests/practice-metronome-timing.spec.ts`, tag `@timing`):
   the `e2e` build exposes a test-only probe (`window.__metronomeProbe`, enabled only when
   `#practice-engine` carries `data-metronome-probe`, rendered only when compiled with `:test_routes`) returning scheduled click times and indicator paint
   times; run 60 s at 120 bpm with the page hidden via a second tab in front for part of it, assert
   intervals ≤ 5 ms and indicator−click ≤ 20 ms. The 10-minute variant runs with
   `TIMING_LONG=1` in the manual procedure.
3. **Documented manual measurement** (quickstart § 6): real device, loopback/external recording of
   the audio output for 10 min at 120 bpm with the tab in background and a clip playing, onsets
   detected with the provided Node script `e2e/support/onsets.ts`; results appended to
   `docs/operations/performance-log.md` before merge.

**Rationale**: Principle III requires automated verification or a documented procedure; we provide
both, plus the spec's clarification asks for simulated-clock tests at 40/120/240 bpm.

**Alternatives considered**: Only manual measurement — not repeatable in CI. Only simulated clock —
does not exercise real browser throttling.

## R-17 — Dependencies

**Decision**: No new Hex or npm packages. Web Audio, `localStorage`, Web Locks, IndexedDB, `Intl`
are platform APIs already used by 006/007. One migration.

**Rationale**: Principle VI simplest solution; lockfiles unchanged.

**Alternatives considered**: Tone.js or similar audio libraries — heavy for two synthesized clicks
and a scheduler.
