# Contract: Practice protocol changes (LiveView replies and `POST /practice/facts`)

Delta over the existing practice protocol (`load`, `load_day` hook events and
`POST /practice/facts`, handled by `FretmonkWeb.PracticeLive`, `Fretmonk.Practice` and
`FretmonkWeb.PracticeFactController`). Covers FR-010–FR-021. Anything not listed is unchanged.

## `load` / `load_day` replies (server → `PracticeEngine` hook)

```ts
type ServerBlock = {
  id: string            // plan_blocks UUID; unchanged; unique across plans
  plan_id: string       // NEW: the plan this block belongs to
  position: number      // position inside its plan's day
  // …all other fields unchanged
}

type PlanGroup = {id: string; name: string}   // NEW

type LoadReplyOk = {
  status: "ok"
  plan_id: string | null      // the single contributing plan; null when 2+ contribute
  plans: PlanGroup[]          // NEW: contributing plans in plan order (empty on a rest day)
  today_weekday: number
  rest_day: boolean           // true only when no active plan has blocks today
  day_counts?: Record<string, number>   // per weekday, summed over active plans
  practiced_weekday: number | null
  blocks: ServerBlock[]       // grouped by plan (plan order), then position; ≤ 90
  state?: SavedState | null   // stored day state; MAY hold entries of blocks not in `blocks`
  tempo_entries?: ServerTempoEntry[] | null
}
```

`DayReply` `"ok"` gains the same `plans` field and `plan_id` on blocks. `"no_plan"` still means
no active plan; `"empty"` means no active plan has blocks that weekday.

Single-plan compatibility: with one contributing plan the reply equals today's plus `plans` (one
item) and `plan_id` on each block; the screen shows no group heading (SC-007).

## Facts (`POST /practice/facts`, device → server)

| Fact | `plan_id` sent by device | Limits | Server behavior |
|---|---|---|---|
| `day_state` | single contributing plan or `null` | `state.blocks` ≤ **90** entries (was 60) | per-block merge into stored state (`stored || sent`) when `saved_at` not older |
| `block_completed`, `block_restarted` | the block's plan | `state.blocks` ≤ 90 | same merge; `block_restarted` also removes the id from `counted_block_ids` |
| `session_completed` | plan shared by all `blocks`, else `null` | `blocks` 1..**90** (was 30), each `duration_minutes ∈ 5..120 step 5`; sum ≤ **10,800** | one `practice_sessions` row; already counted blocks dropped; duplicate `session_id` → duplicate |
| `tempo_logged`, `tempo_deleted` | unchanged | unchanged | unchanged |

`plan_id` handling is unchanged: an owned plan (active or not) is stored, a foreign or missing one
becomes `NULL`; a fact is never refused because the active set changed (FR-021). Over-limit
payloads answer `{:invalid, :state}` / `{:invalid, :blocks}` as today.

## Device behavior (`assets/js/practice/*`)

- `createSession` receives `plans` and per-block `planId`; `Session` gains `plans`.
- `restore()`: entries = older snapshot's blocks overlaid by the newer snapshot's blocks; focus and
  `saved_at` from the newer; then `mergeState` keeps only the session's blocks.
- Day-state facts carry only the open session's blocks (≤ 90).
- Variation memory key uses the block's `planId`; the summary-mark key uses
  `planId ?? plans.map(p => p.id).join("+")`.
- An open screen is never rebuilt when the active set changes elsewhere (FR-016).
