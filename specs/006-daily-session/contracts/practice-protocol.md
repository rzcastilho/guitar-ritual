# Contract: Practice engine ⇄ server protocol

Two channels (R-04, R-08): LiveView events for reading the session while `/practice` is mounted, and
one HTTP endpoint for writing pending facts from any page. Payloads are never logged.

## 1. LiveView events (`PracticeEngine` hook → `PracticeLive`)

### `load` — `pushEvent("load", {date: "YYYY-MM-DD", weekday: 1..7}, reply)`

Sent once from `mounted` (never from `reconnected`: the date is fixed, FR-012). Replies:

```jsonc
{"status": "no_plan"}                                   // also rendered server-side as #practice-no-plan
{"status": "invalid", "message": "<catalog text>"}      // date outside the window (device clock wrong)
{"status": "ok",
 "plan_id": "uuid",
 "today_weekday": 3,
 "rest_day": false,
 "day_counts": {"1": 3, "2": 0, "3": 4, "4": 0, "5": 2, "6": 0, "7": 0},
 "practiced_weekday": 3,                                // null on a rest day with no earlier choice
 "blocks": [{"id": "uuid", "position": 0, "duration_minutes": 10, "notes": "…",
             "tools": ["metronome"], "exercise_name": "…", "category": "technique",
             "instructions": "…"}],
 "state": null | {"focus_block_id": "uuid|null",
                  "blocks": {"uuid": {"remaining_ms": 240000, "completed": false}},
                  "counted_block_ids": ["uuid"], "saved_at": "2026-12-08T13:00:00.000Z"}}
```

A server error replies `{"status": "retry", "message": …}`; the hook retries `load` with the same
backoff as the outbox and shows the loading notice meanwhile.

### `load_day` — `pushEvent("load_day", {date, weekday}, reply)`

Rest-day choice. Replies `{"status": "ok", "plan_id", "practiced_weekday", "blocks", "state"}`,
`{"status": "empty", "message"}` (day without blocks), `no_plan`, `invalid`, `retry`. While
disconnected the hook does not send it and shows `practice.rest.offline`.

## 2. HTTP — `POST /practice/facts`

- Pipeline `:practice_json`: `accepts ["json"]`, `fetch_session`, `protect_from_forgery`
  (token in `x-csrf-token`, read from `<meta name="csrf-token">`), `fetch_current_scope`.
  The controller answers `401` itself when there is no scope (no redirect).
- Body: one fact (data-model.md § 5), `Content-Type: application/json`, ≤ 64 KB.

```jsonc
{"id": "uuid", "kind": "day_state", "date": "2026-12-08", "weekday": 2, "plan_id": "uuid",
 "state": {"focus_block_id": "uuid", "saved_at": "2026-12-08T13:00:00.000Z",
           "blocks": {"uuid": {"remaining_ms": 240000, "completed": false}}}}

{"id": "uuid", "kind": "block_completed",  …, "state": {…}, "block_id": "uuid"}
{"id": "uuid", "kind": "block_restarted",  …, "state": {…}, "block_id": "uuid"}
{"id": "uuid", "kind": "session_completed", "date": "2026-12-08", "weekday": 2, "plan_id": "uuid",
 "session_id": "uuid", "blocks": [{"block_id": "uuid", "duration_minutes": 10}]}
```

| Response | Meaning | Client action |
|---|---|---|
| `200 {"status":"ok"}` | applied | remove fact, send next |
| `200 {"status":"duplicate"}` | already applied / nothing new to count | remove fact, send next |
| `422 {"status":"invalid","field":…}` | malformed — will never succeed | remove fact, announce `practice.fact.rejected`, send next |
| `401` / `403` | signed out, expired, or CSRF mismatch | hold the whole queue, show `practice.fact.sign_in` (text + link to sign in), retry after next page load |
| `5xx`, network error, 10 s timeout | transient | keep at head, backoff 1, 2, 4, 8, 16, 30 s (last repeats); retry at once on `online`, hook `reconnected`, page load |

## 3. Client outbox rules (`assets/js/practice/outbox.ts`)

1. Facts are appended in the order they are produced; each carries `owner_id = currentOwnerId()`.
2. One sender at a time across tabs: `navigator.locks.request("guitar-ritual-outbox", …)`; without
   Web Locks the tab sends only while `document.visibilityState === "visible"`.
3. Only facts whose `owner_id` equals the signed-in user are sent; others wait for that owner.
4. Consecutive unsent `day_state` facts for the same `(date, weekday)` are coalesced into the newest.
   `block_*` and `session_completed` are never coalesced or reordered.
5. A fact is deleted from IndexedDB only after a `200` or `422`.
6. `hasPending()` drives the per-block "pendente" marker, the header marker, the polite
   announcement when the first fact becomes pending and when the queue empties ("salvo"), and the
   app-wide `beforeunload` warning.
7. `startOutbox()` is called from `app.ts` on every signed-in page (`body[data-user-id]`).

## 4. Test-only routes (compiled with `:test_routes`)

| Route | Effect |
|---|---|
| `POST /__test__/practice/fail-next-fact` | next `record_fact` raises a DB error → `503` |
| `GET /__test__/practice/sessions?date=YYYY-MM-DD` | `[{id, date, weekday, minutes, block_count}]` of the signed-in user |
| `POST /__test__/plans/seed` (extended) | per group optional `instructions`, `notes`, `tools` |
