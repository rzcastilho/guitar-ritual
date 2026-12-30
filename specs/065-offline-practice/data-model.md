# Data model: Start practice without a connection (065)

No server table, column or migration is added. No new kind of data reaches the server (FR-025). All
new state lives on the device, in the existing IndexedDB database `guitar-ritual`, upgraded from
version 2 to 3 (additive: two new object stores, no change to `day_states`, `outbox`, `streaks`).

## 1. Kept week (`kept_weeks` object store, key `owner_id`)

One record per account on the device; only the last signed-in account has one (FR-020).

| Field | Type | Rule |
|---|---|---|
| `owner_id` | string | The account id (`body[data-user-id]` when it was fetched). Key. |
| `week_start` | ISO date | Monday of the week containing the device date used for the fetch. |
| `week_end` | ISO date | `week_start + 6`. |
| `confirmed_at` | ISO-8601 UTC | The server's time of the answer; drives the "Plan from" line (FR-012). |
| `locale` | `"en" \| "pt-BR"` | The account's language at fetch time; the shell's language offline. |
| `time_zone` | IANA name | The zone the device sent (`time_zone.ts`, America/Sao_Paulo fallback). |
| `days` | array of 7 `KeptDay` | One per date of the week, in date order. |
| `streak` | `StreakSnapshot \| null` | Last streak the server gave (062); also mirrored to `streaks`. |
| `csrf_token` | string | Token for `POST /practice/facts` from the shell (research R-06). |
| `schema` | integer | Payload version (`1`); a record of another version is ignored, not migrated. |

`KeptDay`:

| Field | Type | Rule |
|---|---|---|
| `date` | ISO date | Inside `week_start..week_end`. |
| `weekday` | 1..7 | ISO weekday of `date`. |
| `status` | `"ok" \| "empty" \| "no_plan"` | Same meaning as the `load` reply of `PracticeLive`. |
| `opening` | object \| null | Exactly the `load` reply payload for that date (plans, blocks, exercise content, tablatures and variations, fretboard, chords, Note Reader material, speed trainer settings, video and audio addresses, entitlements, the server's day state), without the streak. `null` unless `status == "ok"`. |

Validation and rules:

- Written only from a `200` of `GET /practice/week` whose `owner_id` equals the current owner; a
  failed or non-`200` refresh leaves the record unchanged (FR-002).
- Usable for offline start only when `owner_id == currentOwner()`, no owed sign-out marker exists, and
  the device's today (date in the device's zone) is inside `week_start..week_end` (FR-003, FR-015).
- Holds no email, photo, audio or other account's data; user text is stored raw and rendered as plain
  text (FR-025).
- Removed by `removeOwner(owner_id)` (sign-out, FR-017) and by `removeOthers(current)` when another
  account signs in (FR-020).

State transitions: `absent → kept` (first refresh) → `kept` (replaced on every refresh) →
`absent` (sign-out, other account signs in). A record whose week no longer contains today stays until
the next refresh but is never used.

## 2. Device bookkeeping (`device` object store, key `name`)

| Record `name` | Value | Rule |
|---|---|---|
| `sign_out_owed` | `{owner_id, at}` | Written by an offline sign-out (FR-019). Read by the service worker before every navigation; deleted after `POST /sign-out/device` answers `204` or `401`. |

The device owner itself stays in localStorage `fretmonk-owner` (`session_owner.ts`); a confirmed
sign-out now removes it (it is still never cleared by an expired sign-in, FR-021).

## 3. Pending fact (existing `outbox` store, unchanged)

Reused as delivered (`store.ts` `OutboxRecord`): `seq` (send order), `owner_id`, `attempts`,
`created_at`, `fact` (`id`, `kind`, `date`, `weekday`, `plan_id`, kind-specific fields). Kinds:
`day_state`, `block_completed`, `block_restarted`, `session_completed`, `tempo_logged`,
`tempo_deleted` (FR-032, no new kind). `date` is the session date fixed when the practice screen
opened (FR-010). Lifecycle: `queued → sending → removed on 200 (applied/duplicate) | removed and told
once on 422 (FR-022) | kept on 401 (held until the same owner signs in) | kept on network error or
5xx (retry with the delivered back-off)`.

## 4. Day state mirror and streak (existing `day_states`, `streaks`, unchanged)

Offline resume (FR-031) merges, for `(owner, today, weekday)`: the server day state inside the kept
day's `opening`, then the device's `day_states` record when its `saved_at` is newer. Both are removed
by `removeOwner` (FR-017, FR-033).

## 5. Server-side entities touched (read only)

- `Fretmonk.Practice.open_week/3` reads the same plans, blocks, exercises, day states, entitlements
  and streak as `open/3`; it writes nothing.
- `Fretmonk.Practice.record_fact/2` is unchanged; idempotency per kind is covered by new tests
  (research R-12).
- The user session token (`Fretmonk.Accounts`) is deleted by `POST /sign-out/device` exactly as
  `DELETE /sign-out` deletes it.

## 6. Offline notice and "Plan from" line (UI state, not stored)

| Element | Derived from |
|---|---|
| `#offline-notice-back-to-practice` | shown when a usable kept week (§ 1 rules) exists for today and the path is not `/practice`. |
| `#practice-plan-from` | shown only when the engine runs on the kept-week host; text from `formatConfirmedAt(confirmed_at)`. |
