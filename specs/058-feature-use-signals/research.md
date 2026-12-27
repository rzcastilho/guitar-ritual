# Research: Feature-use signals for the team

Feature 058 (backlog id 003, `009-pro-groundwork/003-feature-use-signals`). Every decision below
resolves a technical unknown of the plan; behavior is fixed by `spec.md` (Clarifications).

## R-01 Storage: a new table, not new types in `usage_events`

- **Decision**: a new table `feature_use_events (account_id uuid, feature text, date date)` with the
  primary key `(account_id, feature, date)`. No surrogate id, no timestamps, no foreign key to `users`.
- **Rationale**: the natural key *is* the "at most one per account, feature and day" rule (FR-003),
  so the database enforces it with `ON CONFLICT DO NOTHING` whatever path the event takes (resend,
  second tab, second device). The four signals of spec 029 query `usage_events` by `type`; a separate
  table makes it structurally impossible for them to count feature-use events (FR-012), and the
  `usage_events_type_valid` check constraint and its backfill stay untouched.
- **Alternatives considered**: (a) a fifth `usage_events.type` `feature_used` plus a `feature`
  column: adds a nullable column meaningless for the four existing types and a partial unique index;
  every existing query would keep working but the row would hold a fourth fact for old types.
  (b) Nine new `type` values (`feature:speed_trainer`, ...): needs an altered check constraint per
  new feature and a partial unique index on `(account_id, type, date)`; the random event `id` would
  defeat client-side idempotency. Rejected for (a) and (b): more moving parts for the same result.

## R-02 Closed list of features, extendable without migrating events

- **Decision**: the list lives in one place, `Fretmonk.Metrics.features/0`
  (`[:speed_trainer, :note_reader, :recorder, :backing_audio, :speed_control,
  :tab_variation_switching, :fretboard_editing, :multiple_active_plans, :older_history]`), used by the
  `Ecto.Enum` of the schema, by the request parser (string → atom through a precomputed map, never
  `String.to_atom/1`) and by the metrics query. The client mirrors the list as a TypeScript union
  `FeatureName` in `assets/js/feature_use.ts`. No database check constraint on `feature`.
- **Rationale**: FR-016. Adding a tenth name is a one-line change in each list; no row or
  constraint is migrated. The server is the gate: an unknown name is ignored (FR-008).
- **Alternatives considered**: a check constraint like `usage_events_type_valid`: it would force a
  migration per new feature (no row change, but still a migration). Rejected as unnecessary; the
  application validates every write.

## R-03 Anonymization in the same single step

- **Decision**: a migration replaces the body of `usage_events_anonymize()` (`CREATE OR REPLACE
  FUNCTION`) so it updates `usage_events` and then `feature_use_events` with the **same** `new_id`.
  The `BEFORE DELETE ON users` trigger is unchanged. `down` restores the previous body.
- **Rationale**: FR-013 requires one random identifier shared by all the person's events, stored
  nowhere else, in the same step as the existing events. Reusing the function keeps
  `Fretmonk.Accounts.delete_user/1` and the account-deletion screen (spec 036) unchanged.
- **Alternatives considered**: a second trigger with its own `gen_random_uuid()`: the person's
  events would carry two random ids, which contradicts "one shared random identifier". Rejected.
- **Race with deletion**: writes take `FOR KEY SHARE` on the `users` row inside the insert
  transaction and insert nothing when the account is gone, exactly as
  `Fretmonk.Metrics.Workers.RecordEvent` does, so no event can land after the trigger ran and keep
  the real id.

## R-04 Where each trigger fires (client or server)

- **Decision**: eight triggers run on the device, one on the server.

  | Feature | Where | Moment |
  |---|---|---|
  | `speed_trainer` | `assets/js/practice/engine.ts` (where `programFor(settings)` is applied with the speed trainer enabled) | a speed-trainer run starts |
  | `note_reader` | `assets/js/practice/note_reader.ts` `start()` | listening begins (microphone granted); an open panel that never starts records nothing |
  | `recorder` | `assets/js/practice/recorder_capture.ts` (after `MediaRecorder.start`) | a recording starts; a discarded take still counts |
  | `backing_audio` | `assets/js/audio_player/controller.ts` `startPlayback()` | playback of an exercise's audio starts, on every screen hosting the player |
  | `speed_control` | `assets/js/clip_player/controller.ts` and `assets/js/audio_player/controller.ts` | playing with rate ≠ 1: playback starts at such a rate, or `setRate` changes to one while playing |
  | `tab_variation_switching` | `assets/js/tablature/switcher.ts` `choose(index)` | the user picks a variation other than the one shown; the initial choice and the `variation_memory` restore never count |
  | `fretboard_editing` | `assets/js/fretboard/editor.ts` `apply(next)` | a user edit changes the region or manual drawing (add, move, change, remove); opening or viewing never counts |
  | `multiple_active_plans` | `assets/js/practice/engine.ts` (session start) | a session starts and the loaded session lists more than one plan (`plans.length > 1`, `Practice.open/2`) |
  | `older_history` | `lib/fretmonk_web/live/progress_live.ex` (after a week is loaded) | the loaded Monday is on or before `base.monday − 28` (4th previous week or earlier) |

- **Rationale**: principle II and FR-006: the practice tools run on the device and work offline,
  so their use can only be observed there. The progress history is a LiveView screen that needs
  the server to show a week, so the server already knows the week viewed and the device's date
  (`Progress.resolve_week/3` from connect params); recording it there needs no client code.
- **Alternatives considered**: deriving `multiple_active_plans` on the server in `Practice.open/2`:
  opening the session is not starting it (the spec trigger), and a cached session may start
  offline. Rejected.

## R-05 Device queue: separate from the practice outbox

- **Decision**: a new module `assets/js/feature_use.ts` with its own IndexedDB database
  `fretmonk-feature-use` (v1, store `events`, keyPath `key` = `owner|feature|date`) and an
  in-memory fallback. One record per key with `state: "pending" | "sent"`. `recordFeatureUse(f)` is
  synchronous for its caller (returns `void`, all work in a detached promise, every error
  swallowed). A key already present means "already queued or sent today" and does nothing (FR-003,
  burst edge case). One sender across tabs through a Web Lock `fretmonk-feature-use`; records are
  sent oldest first, one at a time.
- **Rationale**: the practice outbox (`assets/js/practice/outbox.ts`) counts every queued fact in
  the connection banner (`registerPendingSource`) and shows pending markers; the spec forbids any
  indicator for these events (FR-006, clarification on "shown as pending"). A separate database
  avoids bumping `guitar-ritual` v1, whose upgrade path protects practice facts (principle I).
  Keeping `sent` records until their date is two days old stops a second tab from re-queueing a
  sent event; the server's primary key covers every case the device misses (second device).
- **Alternatives considered**: (a) a new fact type in the practice outbox: shows as pending,
  shares the in-order line with practice facts (a held measurement would delay a tempo log).
  (b) A new store in `guitar-ritual` v2: risks the existing upgrade path. Rejected both.

## R-06 Date of use and plausibility window

- **Decision**: the device stamps the date with `localDateFor(new Date(), deviceZone)` from
  `assets/js/time_zone.ts` (the same zone and fallback the progress screen uses). The server
  accepts `server UTC date − 30 ≤ date ≤ server UTC date + 1` (`Fretmonk.Clock.utc_now/0`), and
  ignores anything else; the device drops records whose date is more than 31 days old by its own
  clock. `older_history` uses `base.today` from `Progress.resolve_week/3`.
- **Rationale**: FR-004 and FR-008 (window set in Clarifications). `Clock` lets tests pin the date.
  The window is modeled on the practice date window `Fretmonk.Practice.date_in_window?/1`
  (server UTC date ± 1 day), widened to 30 days backwards for events held offline.

## R-07 Wire protocol and response codes

- **Decision**: `POST /metrics/feature-use`, JSON `{"feature": "...", "date": "YYYY-MM-DD"}`,
  in the `:practice_json` pipeline (session cookie + CSRF header, as `/practice/facts`). Answers:
  `204` for stored, duplicate or ignored (unknown feature, implausible date, removed account);
  `401` signed out; `413` body over 1 KiB; `503` database unavailable. The device removes the
  record (or marks it `sent`) on `204`, drops it on `413` and `4xx` other than `401/403/408/429`,
  keeps it on `401/403` until a later page load under the same owner, and retries `5xx`, `408`,
  `429` and network errors with the `BACKOFF_SECONDS` steps of `assets/js/plan/sync.ts`.
- **Rationale**: the device does not need to tell "stored" from "ignored": both mean "stop
  sending" (FR-008, no error shown). A single `204` keeps the answer free of any information.
  The account is always `current_scope.user.id` (FR-005); the body carries no account id.
- **Alternatives considered**: `200 {"status":"duplicate"}` like practice facts: useful only for
  diagnostics the team does not need. Rejected.

## R-08 Ownership on the device

- **Decision**: each record carries the owner id (`currentOwnerId()`). The sender sends only
  records of the signed-in owner. On every page load, records whose owner differs from
  `currentOwnerId()` are deleted (this includes a signed-out page, where it is `null`, i.e. the
  page after sign-out). `discardOwnerData` in `assets/js/account_delete.ts` gains a step that
  deletes the owner's records.
- **Rationale**: FR-018. Stricter than the practice outbox (which keeps facts across sign-out for
  the returning owner) because a lost measurement is acceptable and a misattributed one is not.

## R-09 Server-side write path

- **Decision**: one function `Fretmonk.Metrics.record_feature_use(account_id, feature, date, today)`
  returns `:stored | :duplicate | :ignored`: validates the name and window, then inserts in a
  transaction with the `FOR KEY SHARE` lock, `on_conflict: :nothing`. The controller calls it
  directly (the device owns the retry). `ProgressLive` schedules it through a new Oban worker
  `Fretmonk.Metrics.Workers.RecordFeatureUse` (queue `metrics`, capped backoff like
  `RecordEvent`, `unique` on account/feature/date for one day), and keeps an assign so the same
  LiveView process schedules at most one job per day.
- **Rationale**: FR-006: a LiveView must never wait on, or crash from, a measurement write; Oban
  gives retry until confirmed, as the constitution's stack table requires for measurement events.
  The HTTP path writes synchronously so the device learns the outcome in one round trip.

## R-10 Team metrics query

- **Decision**: `Metrics.signals/1` gains `feature_use: %{weeks: [...]}` computed by one SQL query:
  the 12 Mondays from `date_trunc('week', today)` (same series as `consistency`), `active` = count
  of distinct `account_id` in the union of `usage_events` rows of type `session_completed` and
  `feature_use_events` rows in the week, and, for every name of `features/0` (passed as a text
  array and `unnest`ed with ordinality to keep the fixed order), the count of distinct accounts with
  that feature in the week. Share = `round(accounts * 100 / NULLIF(active, 0), 1)` with `Decimal`
  half-up rounding in Elixir (reusing the `percent/2` helper); `nil` when `active = 0`.
- **Rationale**: FR-009 to FR-011: a `generate_series × unnest` grid guarantees 108 cells, zero
  when no row matches. Read-only, no write (edge case "reading changes nothing").
- **Index**: `feature_use_events (date)` for the week range scan; the primary key covers lookups by
  account (anonymization trigger `WHERE account_id = OLD.id`).

## R-11 Privacy page text

- **Decision**: `lib/fretmonk_web/controllers/page_html/privacy.html.heex` gains one paragraph
  `#privacy-feature-use` after `#privacy-usage-measurement` (which stays as is): one Gettext
  sentence with a `%{features}` binding, filled with the nine feature names, each its own Gettext
  string, joined in the page language (`priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`). It says
  that once per day and per feature the product records that the account used it and the date,
  records no audio, notes, tempos or content, that audio never leaves the device, and that deleting
  the account removes the link to the person.
- **Rationale**: FR-014, principle V (no hard-coded text). Names inline in a paragraph reuse the
  existing `.prose-page p` style; `.prose-page` has no list rule, so a list would need new CSS.
- **Alternatives considered**: a nine-item `<ul>`: needs new `.prose-page ul/li` rules; rejected.

## R-12 Tests and browser group

- **Decision**: ExUnit for the context, worker, controller, anonymization, metrics grid and privacy
  page; Vitest for `assets/js/feature_use.ts` and each trigger module; one Playwright spec
  `e2e/tests/feature-use.spec.ts` (lands in the `shell` group: no other project's prefix) that drives
  a few triggers in the browser and checks stored rows through a test-support endpoint
  `GET /__test__/metrics/feature-use` and a fault seam `POST /__test__/metrics/fail-next-feature-use`
  (the next write answers `503` once, through `Fretmonk.Exercises.FaultInjection` with a new
  `:feature_use_write` key), both compiled only where the other `/__test__` routes are.
- **Rationale**: constitution gates (server domain logic and client engine have automated tests).
  If `npm --prefix e2e run check:groups -- --union` reports `shell` over 400 tests, the spec is
  renamed into a smaller group's prefix instead of growing `shell`.
