# Contract: Practice protocol delta (008)

Extends [006 practice-protocol.md](../../006-daily-session/contracts/practice-protocol.md) and
[007 practice-protocol-delta.md](../../007-clip-player/contracts/practice-protocol-delta.md).
Metronome actions (on/off, tempo, tap, time signature, mute) produce **no** fact and no server event
(Principle II). Only logging and deleting a clean tempo produce facts.

## 1. `load` / `load_day` replies (status `ok`)

Each block gains two keys; the reply gains `tempo_entries` (research R-06).

```jsonc
{
  "status": "ok",
  "blocks": [
    {"id": "b1…", "exercise_id": "e1…", "exercise_name": "Alternate picking",
     "tools": ["metronome"], "start_bpm": 80, "target_bpm": 120, "clips": [], "…": "006/007 keys"}
  ],
  "tempo_entries": [
    {"id": "t1…", "exercise_id": "e1…", "exercise_name": "Alternate picking", "bpm": 92,
     "logged_at": "2026-12-07T21:10:00.000000Z"},
    {"id": "t2…", "exercise_id": null, "exercise_name": "Old drill", "bpm": 70,
     "logged_at": "2026-12-08T11:00:00.000000Z"}
  ],
  "…": "006 keys unchanged"
}
```

- `tempo_entries` = non-deleted entries of the scope that either belong to an exercise of the
  returned blocks, or have `logged_at ∈ [date − 1 day, date + 2 days)` UTC. Ordered by
  `logged_at`, then `inserted_at`. No duplicates. Never another user's rows.
- `exercise_name` = current exercise name while linked, frozen name otherwise.
- Missing `tempo_entries` (older server during a deploy) maps to `[]`; a block without
  `start_bpm`/`target_bpm` is rendered without the metronome area (006 tools panel).

## 2. `POST /practice/facts` — new kinds

Same pipeline, CSRF, size limit, status codes and client actions as 006 § 2.

```jsonc
{"id": "f…", "kind": "tempo_logged", "date": "2026-12-08", "weekday": 2, "plan_id": "p…",
 "entry": {"id": "t3…", "exercise_id": "e1…", "exercise_name": "Alternate picking",
           "bpm": 88, "logged_at": "2026-12-08T10:04:05.123-03:00"}}

{"id": "f…", "kind": "tempo_deleted", "date": "2026-12-08", "weekday": 2, "plan_id": "p…",
 "entry": {"id": "t3…", "exercise_id": "e1…", "exercise_name": "Alternate picking",
           "bpm": 88, "logged_at": "2026-12-08T10:04:05.123-03:00"}}
```

| Case | Server effect | Response |
|---|---|---|
| `tempo_logged`, new id, own exercise | insert linked row | `200 ok` |
| `tempo_logged`, new id, exercise missing / deleted / another user's | insert **unlinked** row with carried name (R-04) | `200 ok` |
| `tempo_logged`, id already exists (any state, any owner) | nothing | `200 duplicate` |
| `tempo_deleted`, own active entry | set `deleted_at` | `200 ok` |
| `tempo_deleted`, unknown id | insert tombstone (own user, `deleted_at` set) | `200 ok` |
| `tempo_deleted`, own already deleted, or another user's id | nothing | `200 ok` (same as unknown id, FR-022) |
| bpm outside 40–240, `logged_at` < 2026-01-01 or > now + 24 h, bad name/UUID, extra keys | nothing | `422 {"status":"invalid","field":"entry"}` → dropped from queue, `practice.fact.rejected` announced |
| DB failure | nothing | `503` → retried with backoff |

## 3. Outbox additions (`assets/js/practice/outbox.ts`)

1. `tempo_logged` and `tempo_deleted` are never coalesced or reordered (same as `block_*`).
2. `withdraw(entryId): Promise<"withdrawn" | "queued_delete">` — runs under the
   `guitar-ritual-outbox` Web Lock (or the in-tab serial queue without Web Locks): removes an unsent,
   not-in-flight `tempo_logged` fact of the current owner for `entryId` and returns `"withdrawn"`;
   otherwise enqueues a `tempo_deleted` (built by the caller-provided factory) and returns
   `"queued_delete"`. Any queued facts for that entry are never both removed and re-sent.
3. `pendingEntryIds(): Set<string>` — entry ids referenced by facts still in the queue for the
   current owner; refreshed on every `change` event (drives "pending" markers).
4. The 006 `beforeunload` warning already covers these facts (FR-019 last sentence).

## 4. Test-only routes (compiled with `:test_routes`)

| Route | Effect |
|---|---|
| `GET /__test__/practice/tempo-entries` | `[{id, exercise_id, exercise_name, bpm, logged_at, deleted}]` of the signed-in user, including tombstones (asserts "exactly once", SC-004) |
| `POST /__test__/practice/fail-next-fact` (existing) | next fact → `503` |
| `POST /__test__/plans/seed` (existing) | `tools: ["metronome"]`, `start_bpm`, `target_bpm` per group |
| `POST /__test__/practice/tempo-entries/seed` | inserts entries for the signed-in user (`exercise_name`, `bpm`, `logged_at`) for US2 fixtures |
