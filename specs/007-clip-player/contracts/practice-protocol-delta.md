# Contract: Practice protocol delta (007)

Extends [006 practice-protocol.md § 1](../../006-daily-session/contracts/practice-protocol.md).
Only the block shape of the `load` and `load_day` replies changes; events, statuses, facts and
`POST /practice/facts` are unchanged. **No player action produces a fact or any server event**
(FR-017).

## `Plans.day_blocks(scope, weekday)` (server, `lib/guitar_ritual/plans.ex`)

Returns `nil` (no plan) or `%{plan_id, blocks}` where every block map gains:

| Key | Type | Notes |
|---|---|---|
| `exercise_id` | uuid string | Block's exercise |
| `clips` | list | Clips of that exercise ordered by `position` asc; `[]` when none |

Each clip map: `%{id, video_id, start_seconds, end_seconds, name, loop}` — exactly these keys
(no timestamps, no `exercise_id`). Fetched with one query over the blocks' exercise ids
(`Repo` calls use `log: false`, like the rest of `Plans`).

## Reply example (`load`, status `ok`)

```json
{
  "status": "ok",
  "plan_id": "…",
  "today_weekday": 2,
  "rest_day": false,
  "practiced_weekday": 2,
  "blocks": [
    {
      "id": "b1…", "position": 0, "duration_minutes": 10, "notes": "", "tools": [],
      "exercise_name": "Alternate picking", "category": "technique", "instructions": "",
      "exercise_id": "e1…",
      "clips": [
        {"id": "c1…", "video_id": "dQw4w9WgXcQ", "start_seconds": 135, "end_seconds": 165,
         "name": "Solo intro", "loop": true}
      ]
    }
  ],
  "state": null
}
```

## Client mapping (`assets/js/practice/session.ts`)

`ServerBlock.clips` → `PracticeBlock.clips: Clip[]` with
`{key: id, videoId: video_id, start: start_seconds, end: end_seconds, name, loop}`. Missing
`clips` (older server during deploy) maps to `[]`.

## Guarantees

- Freshness: values are read at `load`/`load_day` time, so reopening Practice shows the latest
  saved clips (FR-013, US6-1/2).
- No request on focus change (US6-3): the engine never pushes an event when the focus block
  changes besides the existing `day_state` fact to the outbox (006 behavior, unchanged).
- Payload bound: ≤ 30 blocks × ≤ 20 clips.
- Ownership: clips only for exercise ids of the scope's own plan blocks.
