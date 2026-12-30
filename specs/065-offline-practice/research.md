# Research: Start practice without a connection (065)

Phase 0 of the plan. Every decision below was checked against the code as delivered on
`feature/065-offline-practice` (base: 064 installable app). No item is left as NEEDS CLARIFICATION.

What already exists and is reused unchanged:

- `assets/js/sw.ts` (064, R-13): caches only `/offline` (`fm-offline-v2`) and answers failed
  navigations with it; no `clients.claim()`.
- `assets/js/practice/store.ts`: IndexedDB `guitar-ritual` v2 with `day_states`, `outbox`, `streaks`,
  each record carrying `owner_id`; `MemoryStore` fallback; `removeOwner(ownerId)`.
- `assets/js/practice/outbox.ts`: ordered sender over `POST /practice/facts`, one sender across tabs
  (Web Lock `fretmonk-outbox`), a fact removed only on `200`/`422`, `held` while signed out (`401`),
  other owners' facts kept and never sent for the current owner.
- `assets/js/session_owner.ts`: device owner from `body[data-user-id]`, kept in localStorage
  `fretmonk-owner`, never cleared on expiry.
- `Fretmonk.Practice.record_fact/2`: idempotent per fact id (`on_conflict: :nothing,
  conflict_target: :id` for block/session/tempo facts; day state upserted on
  `[:user_id, :date, :weekday]`); `Fact.decode/1` accepts any date from the floor up to tomorrow, so an
  old offline fact is not refused for its age.
- `FretmonkWeb.PracticeLive`: renders the shell; the `PracticeEngine` hook asks the day with the
  `load` event (`Practice.open/3`), which is limited to ±`practice_date_window_days` (1 in prod) of the
  server's UTC date.

## R-01 Where the kept week comes from

- **Decision**: a new session-authenticated JSON endpoint `GET /practice/week?date=YYYY-MM-DD&tz=…`
  (contracts/http-practice-week.md) answered by a new `Fretmonk.Practice.open_week/3`. It returns, for
  the seven dates of the week that contains the device's `date` (the week the product uses for "today",
  Monday first as in spec 005), the same per-day payload the `load`/`load_day` replies already carry
  (blocks, exercise content, tablatures, fretboard, chords, Note Reader material, speed trainer
  settings, video and audio addresses, the tool entitlements), the server's day state for each date,
  the last streak snapshot, the account's locale, the server's `confirmed_at` time and a fresh
  `csrf_token`. `open_week/3` reuses the per-day builders of `open/3` and `open_day/3`; the window check
  is replaced by "inside the week of a date that is itself inside the window".
- **Rationale**: the kept week must be refreshable from any signed-in page (practice, plan, exercises,
  FR-002), not only from the practice LiveView; a plain `fetch` from a shared client module does that
  without a LiveView event on every screen. Reusing the per-day builders guarantees "same content as
  online" (US1 AS1).
- **Alternatives considered**: a `load_week` LiveView event on `PracticeLive` only (rejected: the plan
  and exercise screens could not refresh it); caching the `/practice` HTML in the service worker
  (rejected: the day is drawn by the hook from a LiveView reply, so the cached HTML has no blocks, and
  account HTML in the shared Cache API would outlive sign-out).

## R-02 Where the kept week is stored on the device

- **Decision**: a new object store `kept_weeks` in the existing IndexedDB database `guitar-ritual`
  (version 2 → 3, additive upgrade), keyed by `owner_id`, one record per account (data-model.md § 1).
  A new client module `assets/js/practice/kept_week.ts` owns read, replace, `removeOthers(ownerId)` and
  removal; `PracticeStore.removeOwner` is extended to delete the owner's kept week too. The
  in-memory fallback keeps it for the page only (then offline start is unavailable, FR-023, no nag).
- **Rationale**: constitution stack row "Installed app and offline start: the kept week in IndexedDB,
  separated by account and removed on sign-out". The same database already holds the day states and
  outbox, so one `removeOwner` covers FR-017.
- **Alternatives considered**: a separate database (rejected: two upgrade paths and two clean-ups);
  localStorage (rejected: 5 MB, synchronous, string only; tablatures can be large); Cache API (rejected:
  readable by URL, not by owner).

## R-03 The offline document becomes the offline app shell (no new route)

- **Decision**: `/offline` (already a registry row, "Offline") is rebuilt as an account-free app shell:
  it links the digested `app.css` and `app.js`, carries the top bar, an empty practice mount
  (`#practice-offline-root`) and the existing notice markup (`#offline-notice`), plus
  `data-precache` listing the extra static files the practice engine fetches at run time (tuner and
  Note Reader AudioWorklet modules, chime and metronome samples, fonts). The service worker caches the
  document and every listed and linked `/assets/...` file. On load, `app.ts` decides:
  `location.pathname === "/practice"` and a usable kept week for today → mount the offline practice;
  otherwise → show the notice, with "Back to today's practice" when a kept week covers today (FR-014,
  FR-030). The address bar keeps the address the person asked for.
- **Rationale**: spec says "no new route and no new screen"; the document holds no account data, so a
  shared cache entry is safe after sign-out (Principle IV). Inline CSS is dropped because the practice
  screen needs the full stylesheet.
- **Alternatives considered**: a second cached document `/practice/offline` (rejected: a new page
  route needs a registry row and duplicates the notice); runtime caching of every asset on fetch
  (rejected: the first controlled load is the second load, so a device used once would have nothing).

## R-04 When the shell is served instead of the network

- **Decision**: in `sw.ts`, navigations to `/practice` race `fetch` against a 5 000 ms timer; on
  network error or timeout the cached shell answers. Every other navigation keeps the 064 behavior
  (fallback to the shell on network error only). A late network answer is discarded by the worker (the
  navigation was already answered), so it never replaces a running block (FR-013, spec Q "when does
  the 5-second wait start"). Cache name bumps to `fm-offline-v3`; refresh of the shell and its assets
  builds a new cache and swaps atomically, triggered by a `refresh-shell` message posted by `app.ts`
  on every connected page load and by the existing `language-changed` message.
- **Rationale**: matches FR-003's "no connection, or no answer within 5 seconds"; keeps 064's
  no-`clients.claim()` rule.
- **Alternatives considered**: client-side timeout in `app.ts` (rejected: with no connection the page
  never arrives to run it); `navigationPreload` (rejected: adds nothing with a 5 s race and is not
  supported everywhere).

## R-05 Running the practice engine without a LiveView

- **Decision**: introduce a small host interface in `assets/js/practice/host.ts`
  (`load(date, weekday)`, `loadDay(date, weekday)`, `streak(date)`, `onConnection(cb)`), with two
  implementations: `liveViewHost(hook)` wrapping the existing `pushEvent` calls (behavior unchanged) and
  `keptWeekHost(week)` answering from the kept week plus the device's mirrored day state (FR-031). The
  `PracticeEngine` hook becomes a thin adapter over `mountPracticeEngine(el, host)`; the shell calls the
  same function. `session_id`, dates and fact production stay in the engine, so the offline session
  queues exactly the same fact kinds (FR-032).
- **Rationale**: Principle II/stack row "practice engine … mounted as a LiveView hook" stays true
  online; the offline path reuses the same engine, so timing (Principle III) is unchanged.
- **Alternatives considered**: a second, offline-only renderer (rejected: two copies of the session
  UI drift); faking a LiveSocket (rejected: brittle, undocumented internals).

## R-06 Sending facts and replacing the plan when the connection returns

- **Decision**: the outbox is unchanged; on the shell, where no `csrf-token` meta exists, the outbox's
  `csrfToken` option reads the token stored with the latest `GET /practice/week` answer for the owner
  (the endpoint re-issues it on each refresh; a `401` there means the sign-in ended → outbox `held`,
  FR-021). On `online`, the shell refreshes the kept week; when the engine reports no running block and
  no active metronome, tuner or recorder, it re-renders from the refreshed week in place (no reload),
  drops the "plan from" line, and enables video and audio (FR-006, FR-011, FR-013). Facts already
  carry the session date fixed at opening (spec 006 FR-012), so they land on the practiced day (FR-010).
- **Rationale**: the outbox already guarantees order, one sender across windows and
  remove-only-after-confirmation; FR-009 rests on the server's per-id idempotency, verified in R-12.
- **Alternatives considered**: `location.reload()` once idle (rejected: FR-006 says without reloading,
  and a reload re-runs the 5 s race).

## R-07 Refresh triggers for the kept week

- **Decision**: `assets/js/practice/kept_week.ts` exports `refreshKeptWeek()`, called by `app.ts` after
  `phx:page-loading-stop` on `/practice`, `/plan`, `/plans` and `/exercises*` when a user is signed in
  and online, and on a window event `phx:kept-week-stale` that `PlanLive`, `PlansLive` and
  `ExerciseEditorLive` push after a successful save. Calls are debounced (2 s), run in idle time, use
  `cache: "no-store"`, and a failure leaves the previous record (FR-002).
- **Rationale**: simplest set covering the spec's list; no server-side push infrastructure.
- **Alternatives considered**: Oban or PubSub pushes to every device (rejected: needs open sockets and
  adds nothing the next page load does not).

## R-08 Account binding, sign-in of another person, expired sign-in

- **Decision**: the kept week is used only when `currentOwner()` equals its `owner_id`, where offline
  `currentOwner()` is the stored device owner (`fretmonk-owner`) and online it is `body[data-user-id]`.
  When a different account signs in (`initSessionOwner().changed`), `kept_weeks.removeOthers(current)`
  runs before anything else; other owners' outbox facts stay held as delivered (FR-020). Expiry does not
  clear the owner (FR-021).
- **Rationale**: reuses `session_owner.ts` semantics delivered by the system-states feature.
- **Alternatives considered**: encrypting kept data per account (rejected: no key available offline
  that the next user of the device could not also use; deletion is the real protection).

## R-09 Sign-out: warning, offline sign-out and the owed server sign-out

- **Decision**: a new external hook `SignOutGuard` on the account menu's sign-out form. Press 1: if the
  owner has pending facts, the form shows an in-place warning (`#sign-out-warning`) with the count,
  "Sign out anyway" (`#sign-out-confirm`) and "Stay signed in" (`#sign-out-cancel`), following the
  two-press pattern of `two_press_delete.ts`; with 0 pending it proceeds at once. Proceeding: clear
  the owner's device data (`removeOwner`, kept week, streak, owner key), then submit the form. When
  offline, the device writes an owed-sign-out marker (IndexedDB `device` store, readable by the service
  worker), shows the shell's notice as signed out, and does not submit. The worker, on the first
  navigation while the marker exists and the network answers, first calls
  `POST /sign-out/device` (contracts/http-sign-out-owed.md), clears the marker on `204`, then fetches
  the navigation, which the server now answers as signed out (FR-019).
- **Rationale**: no dialog (spec), and the marker must be acted on before the server renders any
  account page, which only the worker can guarantee.
- **Alternatives considered**: running the owed sign-out from `app.ts` (rejected: the account page
  would already be on screen); a CSRF-exempt `DELETE /sign-out` (rejected: reuses the browser route;
  the dedicated endpoint requires a custom header and `Sec-Fetch-Site: same-origin`, which a
  cross-site form cannot send).

## R-10 Text, formats and language on the shell

- **Decision**: every new text goes to the client text catalog (`assets/js/i18n/`) and, for
  server-rendered parts of the shell and the menu, to Gettext (`priv/gettext`), PT and EN. The shell
  takes the language from the kept week's `locale` (fallback: the language the shell was cached in).
  The "Plan from …" line uses one new client formatter `formatConfirmedAt(iso, now, locale, tz)` in `assets/js/i18n/format.ts`,
  the existing client formatter module (04-patterns § 5.3): weekday + time within six days, date +
  time otherwise.
- **Rationale**: Principle V and VIII rule 3 (one formatter per data format).
- **Alternatives considered**: `toLocaleString` inline in the render (rejected by rule 3).

## R-11 Storage failure

- **Decision**: reuse the `MemoryStore` fallback. When `store.persistent === false` and the device is
  offline, adding a fact shows the existing practice alert with a new text "entry could not be kept on
  this device…" (FR-023); with a connection nothing is shown.
- **Rationale / alternatives**: the delivered fallback already keeps the session running; a quota
  probe before every write was rejected as useless overhead.

## R-12 Idempotency of every fact kind (assumption check from the spec)

- **Decision**: verified in code: `block_completed`, `block_restarted`, `session_completed`,
  `tempo_logged`, `tempo_deleted` insert with `on_conflict: :nothing` on the fact or entry id;
  `day_state` is an upsert on `(user_id, date, weekday)` that keeps the latest `saved_at`. Tasks add an
  ExUnit case per kind that posts the same fact twice and a fact for a deleted block/exercise/plan
  (FR-011), and a case for a date six days old (accepted).
- **Rationale**: FR-009 and FR-011 rest on these; no server change expected beyond tests.

## R-13 Video and linked audio offline

- **Decision**: the engine's video and audio sections check the connection (`connection.ts`) before
  loading the YouTube IFrame API or an audio source; offline they render a neutral notice (02 § 8)
  inside the block (`#practice-media-offline-<block>`), and on `online` they load lazily in place.
  Timers and tools are untouched.
- **Alternatives considered**: hiding the media section (rejected: spec says the block keeps their
  place).

## R-14 Tests and where they run

- **Decision**: ExUnit for `open_week/3`, the week controller (auth, owner isolation, no-store, csrf
  token), the owed sign-out endpoint and fact idempotency; Vitest for `kept_week.ts`, `host.ts`, the
  shell boot decision, `SignOutGuard`, the formatter and the worker's routing (tested as pure functions
  extracted from `sw.ts`); Playwright specs `practice-offline-start.spec.ts`,
  `practice-offline-sync.spec.ts`, `practice-offline-plan-change.spec.ts`,
  `account-sign-out-offline.spec.ts` and `offline-notice-back-to-practice.spec.ts`, using
  `context.setOffline(true)` and a route delay for the 5 s case, with service workers allowed. They
  land in the `practice`, `account` and `shell` projects by prefix; `check:groups -- --union` must
  still pass. The 3 s budget (FR-029) is asserted in Playwright on desktop and measured on a mid-range
  phone before merge (pre-merge manual verification), as are the metronome limits offline.
- **Alternatives considered**: a separate `offline` browser group (rejected: the existing groups have
  room, and a new group needs a CI job).
