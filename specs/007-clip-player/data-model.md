# Data Model: Video Clip Player (007)

Phase 1 of [plan.md](./plan.md). **No database change**: no migration, no new table or column.
The feature reads the existing `video_clips` table (004) and adds transient, device-only state.

## 1. Video clip (existing, 004 — read only)

Table `video_clips` (schema `GuitarRitual.Exercises.VideoClip`), unchanged.

| Field | Type | Rules used by the player |
|---|---|---|
| `id` | uuid | Stable key in the session payload and DOM ids (`practice-clip-<id>`) |
| `exercise_id` | uuid → `exercises` | Clips of the block's exercise; owner checked through the user's plan |
| `position` | integer 0..19 | Exercise order; list order in the session |
| `video_id` | string, `^[A-Za-z0-9_-]{11}$` | Only input of the embed and of the open-on-platform URL (FR-016) |
| `start_seconds` | integer 0..43 200 | Clip start |
| `end_seconds` | integer ≤ 43 200, > start, always present | Defined end |
| `name` | string 1..100 codepoints | Untrusted; rendered with `textContent` only |
| `loop` | boolean | Initial value of the loop control (never written by this feature) |

## 2. Block material (session payload, derived)

Added to each block of the `load` / `load_day` replies by `Plans.day_blocks/2`
([contracts/practice-protocol-delta.md](./contracts/practice-protocol-delta.md)).

```text
ServerBlock += {
  exercise_id: uuid,
  clips: [ { id, video_id, start_seconds, end_seconds, name, loop } ]   # ordered by position, 0..20
}
```

- `clips == []` ⇔ no material section for that block (FR-002).
- Computed at screen open only; focus changes reuse it (FR-013). Not stored in IndexedDB
  (`day_states` mirror keeps only per-block timing state as in 006).
- Client type `PracticeBlock.clips: Clip[]` in `practice/session.ts`; `mergeState` passes clips
  through unchanged.

Client `Clip` (shared by session and editor preview, `clip_player/clip_model.ts`):

```text
Clip = { key: string, videoId: string, start: number, end: number, name: string, loop: boolean }
```

(`key` = clip `id` in the session, draft `key` in the editor.)

## 3. Clip playback state (device only, never persisted or sent — FR-017)

Owned by `ClipController` (`clip_player/controller.ts`). Reset on block focus; lost on reload.

| Field | Type | Initial | Rules |
|---|---|---|---|
| `clip` | `Clip \| null` | first clip of block (session) / none (editor) | One selection per player |
| `status` | see state machine | `idle` | |
| `loop` | boolean | `clip.loop` | Reset to `clip.loop` on every select and block focus (FR-006) |
| `rate` | `0.5 \| 0.75 \| 1` | `1` | Kept across `select`, reset on block focus; re-applied after each cue |
| `availableRates` | subset of `[0.5, 0.75, 1]` | all | From platform once ready; others disabled |
| `position` | seconds (video time) | `clip.start` | From adapter poll |
| `duration` | seconds \| null | null | From platform; gives effective end |
| `failure` | `"unavailable" \| "load" \| null` | null | |

Derived values (pure, `clip_model.ts`):

- `effectiveEnd = duration && duration > start ? min(end, duration) : end`
- `length = effectiveEnd − start`
- `elapsed = clamp(position − start, 0, length)`; display `m:ss / m:ss`
  (e.g. clip 135–165 at 147 → `0:12 / 0:30`)
- `decide(status, position)`:
  - `position ≥ effectiveEnd` and status `playing` → `loop` if `loop` else `finish`
  - `position < start` and status `playing` → `to_start`
  - else `none`

### State machine

```text
idle ──select(clip)──▶ loading ──onReady──▶ ready(paused, cued at start)
loading ──error 2/100/101/150──▶ failed:unavailable
loading ──error 5/other | script error | offline | 10 s without onReady──▶ failed:load
ready/paused ──play──▶ playing            playing ──pause──▶ paused
playing ──end reached, loop on──▶ playing (seek start)
playing ──end reached, loop off──▶ finished (paused, elapsed = length, button "Play again")
finished ──play again──▶ playing (seek start)
any ──back to start──▶ same status (finished counts as paused), elapsed 0:00
any ──select(other clip)──▶ loading → (ready →) playing      # picking a clip starts it
failed:load ──try again──▶ loading
any ──stop (block change, summary, leave, remove previewed clip)──▶ idle (adapter destroyed)
playing ──open on YouTube──▶ paused
```

## 4. Editor preview source (draft, read only)

The preview reads, at click time, the row `#clip-row-<key>` hidden inputs
`exercise[clips][i][video_id|start_seconds|end_seconds|name]` and the current `checked` state of
`#clip-loop-<key>`. It never writes to them; the player container has no named form controls, so
`isDirty()` and `phx-change` are unaffected (SC-005).

## 5. Ownership

`Plans.day_blocks/2` already restricts blocks to `scope.user`'s plan; clips are fetched by the
`exercise_id`s of those blocks only, so a user never receives another user's clips. Exercises
referenced by a user's blocks are the user's own (003/005 constraints).
