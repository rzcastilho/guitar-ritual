# Research: Day's practice session (006-daily-session)

Phase 0 of [plan.md](./plan.md). Each entry records the decision, why it was chosen and what was
rejected. The Technical Context left no `NEEDS CLARIFICATION`; the items below resolve every design
question the spec leaves to the plan. Existing building blocks reused: `GuitarRitual.Plans` (005),
`assets/js/plan/model.ts` (`todayFor`, São Paulo fallback), `assets/js/i18n/catalog.ts`,
`assets/js/session_owner.ts` (001 R-15, written for exactly this queue), `offline_indicator.ts`,
`Exercises.FaultInjection` (keyed seam), Oban cron.

---

## R-01 — New context `GuitarRitual.Practice` with two tables

**Decision**: A context `GuitarRitual.Practice` (component "practice session" of the logical
architecture) owns `practice_day_states` (DM-9, one row per user × date × practiced weekday) and
`practice_sessions` (DM-10, one immutable row per completion). It reads plan blocks through a new
read function `Plans.day_blocks/2` so `Practice` never queries `plan_blocks` directly. Every
function takes a `%Scope{}` first, filters by `scope.user.id`, and every Repo call uses
`log: false` (same rule as `Plans`, 005 R-19).

**Rationale**: Constitution stack row "contexts by component"; one table per spec entity; the
pending fact (third entity) lives only on the device.

**Alternatives rejected**: Putting sessions inside `Plans` (mixes two components, and a session must
outlive plan edits); one JSON document per user for all days (no unique key per date/weekday, no
cheap sum per day for the future Progress screen).

## R-02 — Screen = thin LiveView + `PracticeEngine` hook

**Decision**: `PracticeLive` (route `/practice`, already in `live_session :frame`) renders the frame,
the no-plan state (server-known, no date needed), live regions and the `#practice-engine` container
with `phx-hook="PracticeEngine" phx-update="ignore"`. Everything else — header, block list, focus
area, timer, tools panel, summary, rest-day picker — is drawn by the TypeScript hook from the `load`
reply, using `textContent` only. The hook implements `mounted`, `disconnected`, `reconnected`,
`destroyed`.

**Rationale**: Constitution stack row "Practice engine: TypeScript on the client, mounted as a
LiveView hook with `phx-update="ignore"`, using the `disconnected`/`reconnected` callbacks; MUST NOT
depend on a server round trip per event". FR-009/Principle I: once loaded, the session keeps working
offline, which a server-rendered list cannot do.

**Alternatives rejected**: Server-rendered list with JS commands (dies when the socket drops);
a separate SPA bundle (only `app.js` is supported, AGENTS.md).

## R-03 — The session date is computed in the browser once, at hook mount

**Decision**: Extract `todayFor` from `assets/js/plan/model.ts` into `assets/js/time_zone.ts` and
add `localDateFor(now, zone) → {date: "YYYY-MM-DD", weekday: 1..7}` using
`Intl.DateTimeFormat(…, {timeZone, year, month, day, weekday})`, falling back to
`America/Sao_Paulo` for an empty/unknown zone (same rule as 005 R-07; `plan/model.ts` re-imports
it). The hook computes it **once in `mounted`** and stores it; `reconnected` never recomputes it
(FR-012, EC-4.9). A reload computes it again (new day → new state). The server accepts a client
date only if it is within `[utc_today − 1, utc_today + 1]` for `load`, and `≤ utc_today + 1` for
facts (facts may be sent days later).

**Rationale**: The zone is the browser's and is not stored (005); `Intl` carries tz data, so no
server tz dependency. Fixing the date at mount gives the midnight behaviour for free.

**Alternatives rejected**: Server-computed date from a connect param (needs a tz database dependency
and would change on reconnect because LiveView re-mounts); recomputing on `reconnected` (contradicts
FR-012).

## R-04 — Loading: one `load` event, one `load_day` event

**Decision**: After `mounted`, the hook calls `pushEvent("load", {date, weekday})`. The reply
carries the practiced weekday (today's, or the last chosen one on a rest day — R-13), its blocks in
plan order with exercise name, category, instructions, duration, notes and tools, the seven days'
block counts (for the rest-day picker), and the server's day state for `(date, practiced weekday)`.
Choosing another day on a rest day calls `pushEvent("load_day", {date, weekday})` (requires the
connection; offline the picker shows "connect to choose another day"). Contract:
[contracts/practice-protocol.md](./contracts/practice-protocol.md) § 1.

**Rationale**: Same proven pattern as 005 `load`; one round trip after the socket joins keeps the
screen usable well under 2 s for 30 blocks (payload ≤ 30 × instructions). Sending all seven days up
front would multiply the payload by 7 for a rare case.

**Alternatives rejected**: Embedding JSON in the dead render (the date is unknown until the browser
runs); a REST `GET` (a second transport for reads with no benefit).

## R-05 — Timer on a wall-clock deadline

**Decision**: A pure `Timer` model in `assets/js/practice/timer.ts`: when started it records
`endsAt = clock.now() + remainingMs` (`clock.now` = `Date.now`, injectable); remaining time is always
`max(0, endsAt − now)`, never decremented per tick. The display refreshes every 250 ms
(`setInterval`, display only) and immediately on `visibilitychange`/`pageshow`/`focus`. Shown as
`m:ss` with seconds rounded **up** (so 0:00 appears only at true zero). Pause stores the computed
remaining. Remaining is capped to `[0, duration]`.

**Rationale**: FR-009, NFR-9.3, SC-003: correct after background or screen lock; drift ≤ 1 s over
10 min is then bounded only by the 250 ms refresh. `Date.now` keeps advancing while the device
sleeps, whereas `performance.now` pauses on some platforms during sleep (that would show *more*
time after a locked screen).

**Alternatives rejected**: Counting `setInterval` ticks (throttled to ≥ 1 min in hidden tabs —
fails US1-10); `performance.now` only (sleep pause); a Web Worker timer (also throttled, adds a
bundle).

## R-06 — Zero sound scheduled on the audio clock

**Decision**: `assets/js/practice/chime.ts` creates/resumes one `AudioContext` inside the Start click
handler (user gesture → "first tap on start unlocks sound"). On start it schedules a short
synthesized chime (two `OscillatorNode` tones with a gain envelope, no audio file) at
`ctx.currentTime + remainingSeconds`; pause, block switch, restart and complete cancel it
(`stop(0)` + disconnect). When the deadline passes, the engine shows the zero message (role
`alert`, announced) whether or not sound played; if `ctx.state !== "running"` (autoplay blocked) the
message still appears and `data-sound="blocked"` is set on the engine root (test observable;
`"scheduled"`/`"played"` otherwise). A block left at 0:00 and selected again shows the choice with
no sound (FR-023).

**Rationale**: FR-007, EC-4.8/4.11: the audio clock keeps running in a background tab, while
timers are throttled; synthesizing avoids a static asset (only `app.js`/`app.css` bundles). Same
Web Audio family the constitution mandates for the metronome (008 will reuse the context).

**Alternatives rejected**: `<audio>` element triggered by `setTimeout` (late or silent in background
tabs); Notification API (needs a permission prompt, out of scope).

## R-07 — Day state: local mirror + server copy, last write wins

**Decision**: The day state `{date, weekday, plan_id, focus_block_id, blocks: {block_id:
{remaining_ms, completed, running_since?}}, counted_block_ids, saved_at}` is written to the
device's IndexedDB (`guitar-ritual` DB, store `day_states`, key `owner|date|weekday`) on every start,
pause, selection, complete, restart, zero, `visibilitychange→hidden` and `pagehide`, and checkpointed
every 1 s while a timer runs. The same events (not the 1 s checkpoint, which stays local)
enqueue a `day_state` fact (R-08); consecutive unsent `day_state` facts of the same day are
coalesced into the newest one, since only the latest snapshot matters. On `load`, the
engine takes the newer of the local mirror and the server state by `saved_at` (EC-4.10 "most recent
state wins"). Restoring: a block saved paused keeps its `remaining_ms`; a block still marked
`running_since` (the leave could not be saved) is restored paused with
`remaining_at_checkpoint − 1 s` (floor 0), so it is never restored with more time than it had and
never keeps counting while closed. States of another date are ignored (FR-011: next day starts from
scratch).

**Rationale**: FR-011, FR-022, SC-005. The local mirror makes the 1 s crash bound possible without
a server write per second (Principle II); server copy gives cross-tab/cross-device continuity.

**Alternatives rejected**: Server-only state (a write per second, or losing up to the last event on
a crash); `localStorage` (synchronous, shared quota, constitution names IndexedDB for the offline
queue); restoring a crashed running timer from `running_since` to "now" (would count the time the
page was closed — contradicts the clarification).

## R-08 — Pending facts: IndexedDB outbox, one HTTP endpoint, app-wide drain

**Decision**: `assets/js/practice/outbox.ts` keeps facts in IndexedDB store `outbox` (auto-increment
key = order) tagged with the owner id (`currentOwnerId()`), each with a client UUID
(`crypto.randomUUID`). They are sent **one at a time, in order** by `POST /practice/facts` (JSON,
`x-csrf-token` header, session cookie), under a Web Lock `guitar-ritual-outbox` so two tabs never
send concurrently. A fact is removed only on a `2xx` reply (`ok`/`duplicate`) or a `422`
(malformed — never resent, reported). Network error, `5xx` or timeout (10 s) → keep, retry with
backoff 1, 2, 4, 8, 16, 30 s, and immediately on `online`, hook `reconnected`, and page load.
`401/403` (session expired or another account) → hold until the owner signs in again; facts of
another owner are never sent under the current account. The drain is started from `app.ts` on every
signed-in page, so pending facts are "sent the next time the product opens" (EC-5.3) whatever screen
opens first. Pending state is shown in the engine (icon + text per block and in the header, polite
announcement) and by the existing offline indicator. Contract:
[contracts/practice-protocol.md](./contracts/practice-protocol.md) § 2.

**Rationale**: FR-017, SC-004, constitution row "Offline queue: IndexedDB … resent on reconnect,
idempotent on the server". HTTP lets any page drain the queue without the Practice LiveView being
mounted; a Web Lock removes the cross-tab double send.

**Alternatives rejected**: `pushEvent` from the hook (only drains while `/practice` is open, so facts
left by a closed tab wait until the user returns to Practice); a Service Worker Background Sync
(not in Firefox/Safari, and the SW is deliberately minimal, 001 R-13); a new dependency
(`idb`, `localforage`) — the raw API wrapped in ~100 lines is enough.

## R-09 — Server idempotency without a ledger

**Decision**: Every fact type is idempotent on the server, so no change ledger (unlike 005):
- `day_state`: upsert on `(user_id, date, weekday)` applied only if the incoming `saved_at` ≥ the
  stored one (`ON CONFLICT … DO UPDATE … WHERE practice_day_states.saved_at <= EXCLUDED.saved_at`).
  Never touches `counted_block_ids`.
- `block_completed` / `block_restarted`: carry the state snapshot (applied as `day_state`) and the
  block id; `block_restarted` also removes the block id from `counted_block_ids`.
- `session_completed`: carries `session_id` (client UUID) and the completed blocks with their full
  planned durations. In one transaction the day-state row is upserted and locked (`FOR UPDATE`),
  `new = blocks − counted_block_ids`; if empty → `duplicate`; else insert `practice_sessions` with
  `id = session_id` (`ON CONFLICT (id) DO NOTHING`), `block_count = |new|`, `minutes = Σ durations of
  new`, then `counted_block_ids ∪= new`.
Ordering is guaranteed by the single-flight outbox (R-08), so a resent `block_restarted` can only
repeat immediately after itself.

**Rationale**: FR-010 "exactly once per completion" across resend, double tap and two tabs: the
counted set lives on the server and is changed under a row lock; the record's primary key is the
client id, so a replay months later is still a no-op. Simpler than 005's ledger + prune.

**Alternatives rejected**: A ledger table (extra table + worker; the two-tab case still needs the
counted set); deriving records from `day_state` on the server (state is LWW and could be overwritten
by an older-but-later tab, losing a completion).

## R-10 — What a completion counts

**Decision**: A pure function `pendingCompletion(state, blocks)` in `practice/session.ts`: when every
block of the session is completed and at least one completed block is not in `counted_block_ids`,
it returns `{session_id: uuid, blocks: [{block_id, duration_minutes}]}` for the uncounted ones; the
engine enqueues `session_completed` and adds them to the local counted set. It runs after "Complete
block" of the last pending block and once after `load`/merge (spec: day found fully completed on
reopening). `block_restarted` removes the block from the counted set. Minutes are the **full planned
durations** at completion time (validated 5–120, step 5, ≤ 30 blocks).

**Rationale**: FR-010 and the clarify-round-1 answer (option A): re-completion counts only blocks
completed since the previous record; earlier records are never updated (no `UPDATE` path exists on
`practice_sessions`).

**Alternatives rejected**: Recomputing minutes from the current plan on the server (blocks may have
been removed or edited before an offline fact arrives).

## R-11 — Plan changes are merged on reopen, never live

**Decision**: Pure `mergeState(blocks, savedState)`: blocks come from the current plan in plan order;
saved entries for missing ids are dropped (and their ids removed from `counted_block_ids` only
locally — the server keeps history); new blocks start pending with full duration;
`remaining_ms = min(saved, duration × 60 000)`; completed stays completed; the focus block is kept if
it still exists, else the first pending block (first block if none). The server never pushes plan
updates to an open session.

**Rationale**: FR-013, FR-021, EC-4.12 "reflects the plan when reopened, not live".

**Alternatives rejected**: PubSub live updates (contradicts the spec and complicates the timer).

## R-12 — Focus and next-pending rules

**Decision**: `nextPending(blocks, state, fromIndex)` returns the first pending block after
`fromIndex` in plan order, wrapping to the first earlier pending block, else `null` (→ summary).
Initial focus on a fresh day: first pending (first block if none). Selecting a block pauses a
running timer first (FR-005). Block states are derived, never stored: `completed` if flagged,
`in_progress` if it is the focus block and not completed, else `pending` (with "m:ss restantes" when
`remaining < duration`).

**Rationale**: FR-003, FR-008, clarification "at most one block is in progress".

## R-13 — Rest day and the chosen weekday

**Decision**: When today's weekday has no blocks, `load` returns `rest_day: true`, the seven days'
block counts and, if a day state exists for this date with another weekday, the most recently saved
one as `practiced_weekday` with its blocks (reopen where they stopped, FR-024). The picker lists
Monday–Sunday as buttons (empty days `aria-disabled` with "sem blocos"). "Escolher outro dia" returns
to the picker without deleting any state. The choice is offered only on a rest day.

**Rationale**: FR-014, FR-024, J-5 1a. Rows are keyed per practiced weekday so each chosen day keeps
its own state for that date.

**Alternatives rejected**: Storing a separate "chosen day" preference (the latest state row already
says it).

## R-14 — Leave warning only when facts are unsent

**Decision**: `outbox.ts` installs one `beforeunload` listener (app-wide) that calls
`preventDefault()` only while the outbox holds facts of the current owner. In-app navigation away
from Practice shows no dialog: facts are on the device and the app-wide drain keeps sending them on
the next screen. `/practice` stays in `live_session :frame`.

**Rationale**: FR-017 asks for a warning on closing the browser; in-app moves lose nothing, so
blocking them would only add friction (unlike 005, whose changes were memory-only).

**Alternatives rejected**: Reusing `leave_guard.ts` with a dialog (needless for persisted facts);
moving `/practice` to its own `live_session` (full reloads for nothing).

## R-15 — Accessibility and text catalog

**Decision**: Block list = `<ol>` of `<button aria-pressed>` items with visible state text
("Pendente"/"Em andamento"/"Concluído", plus icon); progress = `<progress max value>` with
`aria-valuetext` "30 de 60 min" and visible text; timer `<output>` updated visually each 250 ms but
announced only on start/pause/restart/zero via `#practice-status` (`role="status"`) and
`#practice-alert` (`role="alert"`) for the zero message and failures; pending-fact marker = icon +
text + polite announcement. Focus moves to the focus area heading after "Concluir bloco" and to the
summary heading when it appears. 44 px targets, 320–1920 px single/two-column layout, transitions
disabled under `prefers-reduced-motion`, contrast ≥ 4.5:1 with the existing category tokens used only
as an accent next to the category name. All client strings under `practice.*` in
`assets/js/i18n/locales/pt-BR.json` (plurals via `tn`), server strings via Gettext
(`practice.*`); the catalog coverage test is extended.

**Rationale**: Principle V, FR-020, SC-006.

## R-16 — Untrusted content and logging

**Decision**: Exercise name, instructions and block notes are inserted with `textContent` and styled
`white-space: pre-wrap` (line breaks kept, markup shown literally — Principle IV). The facts endpoint
never logs bodies; `"state"`, `"blocks"` added to `filter_parameters` (defence in depth — they carry
ids and numbers only). No measurement events.

## R-17 — Pruning old day states

**Decision**: Oban cron worker `Practice.Workers.PruneDayStates` at `45 3 * * *` deletes
`practice_day_states` with `date < utc_today − 3` (one day of slack each side of any time zone plus
one for late facts). Completed sessions are kept forever.

**Rationale**: DM-9 "discarded when the day ends"; same pattern as `Plans.Workers.PruneChanges`. A
late `session_completed` for a pruned date simply re-creates the row (R-09) and stays exactly-once
through the record's primary key.

## R-18 — Test seams

**Decision**: `FaultInjection` gains the key `:practice_fact` (next fact fails with a DB error →
`503`, client retries). Test-only routes (compiled with `:test_routes`):
`POST /__test__/practice/fail-next-fact` and `GET /__test__/practice/sessions` (JSON list of the
signed-in user's completed sessions, for Playwright assertions on exactly-once). `seed_plan` gains
optional `instructions`/`notes`/`tools` per group.

## R-19 — Verification strategy and Principle III demonstration

**Decision**:
- ExUnit: context (load shapes, LWW, counted logic incl. re-completion, two-tab duplicate, ownership
  matrix, date window), controller (`/practice/facts` status codes, CSRF, 401), LiveView (`load`,
  `load_day` replies, no-plan state), worker, constraints, logging sentinel, prod build has no test
  routes.
- Vitest (happy-dom): `time_zone.ts`, `timer.ts` (fake clock: 10 min run with 3 min hidden → error
  ≤ 1 s; crash restore never exceeds), `session.ts` (focus, next pending, progress, merge, completion
  counting), `outbox.ts` (in-memory storage adapter: order, backoff, 401 hold, owner filter, no
  duplicate on resend), `chime.ts` (fake AudioContext: scheduled at deadline, cancelled on pause,
  blocked path), `engine.ts` DOM (states as text, announcements).
- Playwright: every user story with `page.clock` (install + `fastForward`/`runFor`), `timezoneId`,
  `context.setOffline`, `visibilitychange` emulation, two pages for two tabs, axe at 320/1280 px,
  keyboard walk; DB assertions through `/__test__/practice/sessions`.
- Principle III ("timer correct after background/locked screen"): automated in Vitest and Playwright
  (`page.clock` 10-minute run with a hidden period, assert displayed vs. elapsed ≤ 1 s), plus a
  documented manual measurement on a real phone (quickstart § 5) recorded in
  `docs/operations/performance-log.md`.

## R-20 — No new dependencies

**Decision**: No Hex or npm package is added. IndexedDB, Web Locks, Web Audio, `Intl`,
`crypto.randomUUID` are platform APIs available in all supported browsers; Vitest tests use injected
adapters instead of `fake-indexeddb`.

**Rationale**: Principle VI (simplest fit); lockfiles unchanged.
