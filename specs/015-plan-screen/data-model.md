# Data Model — Plan Screen (015)

This feature changes **no stored data**: no migration, no schema change, no change to the
`GuitarRitual.Plans` context or to the `load`/`change` sync payloads defined by 005
(`specs/005-weekly-plan/data-model.md`, `contracts/plan-sync-protocol.md`). What follows records
the stored entities the screen reads (for reference), the client view state it renders and the
derived values whose format changes.

## 1. Stored entities (unchanged)

| Entity | Module / table | Fields the screen uses | Rules (unchanged, 005/009) |
|---|---|---|---|
| Plan | `GuitarRitual.Plans.Plan` / `plans` | `id`, `name`, `user_id` | One per user this wave; name defaults to `plan.default_name`; owner checked on every call via `current_scope`. |
| Block | `GuitarRitual.Plans.Block` / `plan_blocks` | `id` (client UUID), `day` 1–7, `position`, `exercise_id`, `duration_minutes`, `start_bpm`, `target_bpm`, `tools`, `notes` | Duration 5–120 step 5; tempos whole 40–240, independent; notes ≤ 2,000 code points; ≤ 30 blocks per day; tools ⊆ {`metronome`} this wave. |
| Exercise (own or template) | `GuitarRitual.Exercises.Exercise` | `id`, `name`, `category`, origin, `default_duration_minutes`, `default_start_bpm`, `default_target_bpm` | Read through `Exercises.list_library/2` (003/009 order, search, single-category filter) and `library_counts/1`. |
| Change | `GuitarRitual.Plans.Change` (embedded, not stored) | `id`, `op`, op fields | Idempotent by `id`; ops `add`, `duplicate`, `update`, `set_tool`, `move`, `remove`. |

## 2. Client view state (`assets/js/plan/model.ts`, unchanged shape)

```text
PlanState
├── planId: string
├── days: Record<1..7, BlockView[]>   # ordered by position
├── selectedDay: 1..7                 # always set; today on load
├── selectedBlockId: string | null    # null on load
├── today: 1..7                       # browser time zone at load/reconnect, America/Sao_Paulo fallback
└── unsaved: Set<string>              # block ids and "day:N" markers (render-time)

BlockView = { id, exerciseId, exerciseName, category, origin?, duration, startBpm, targetBpm, tools[], notes }
```

### Selection transitions (005 FR-004/005, restated for this screen)

| Event | selectedDay | selectedBlockId | Focus after |
|---|---|---|---|
| Load / reconnect (first draw) | today | null | — |
| Reload over an existing state | previous day | previous block if it still exists | unchanged |
| Press day header N | N | null | `#day-N-select` |
| Press block B (day N) | N | B | `#block-B-select` |
| Library add (day full → refused) | unchanged | unchanged | unchanged; `#plan-alert` = day full |
| Library add to selected day N | N | new block | `#block-{new}-select` |
| Move up/down | same | same block | the pressed action |
| Move prev/next day | destination day | same block | the pressed action |
| Duplicate (day not full) | same | the copy | `#block-{copy}-select` |
| Remove | same day | null | `#day-N-select` |
| Stepper −/+ | same | same | same button, or the opposite one if it became disabled |

## 3. Derived values (format changes in this feature)

| Value | Function | Rule | Examples |
|---|---|---|---|
| Day total | `dayTotal(state, day)` → `formatDuration` | `< 60`: "{m} min"; `≥ 60`: "{h}h {mm}" (two-digit minutes) | 0 → "0 min"; 40 → "40 min"; 60 → "1h 00"; 65 → "1h 05" |
| Today's total line | `plan.week.today_note` | "{total} · hoje" / "{total} · today" on `state.today` only | "0 min · hoje" |
| Week total | `weekTotal` → `formatDuration` | same as day total | 245 → "4h 05" |
| Practice days | `studyDays(state)` → `plan.study_days_value` | count of days with ≥ 1 block, 0–7 | "5 de 7" |
| Over-limit day | `isOverLimit(minutes)` | `minutes > 240` (240 not flagged) | 245 → icon + "mais de 4 h" |
| Block metadata | `plan.block.meta` | always whole minutes: "{duration} min · {start}→{target} bpm" | "15 min · 96→120 bpm", "120 min · 130→120 bpm" |
| Library item meta | `plan.library.item_meta` (server) | "{category} · {duration} min" | "Escalas · 15 min" |
| Editor context | `plan.block.context` | "{category} · {day}" | "Escalas · Sexta" |

`formatMinutes` (005, "4 h 5 min") is removed; every caller moves to `formatDuration`.

## 4. Stepper state (client, per editor field)

| Stepper | Input id | min | max | step | − disabled when | + disabled when |
|---|---|---|---|---|---|---|
| Duration | `#block-duration` | 5 | 120 | 5 | value ≤ 5 | value ≥ 120 |
| Starting tempo | `#block-start-bpm` | 40 | 240 | 1 | value ≤ 40 | value ≥ 240 |
| Target tempo | `#block-target-bpm` | 40 | 240 | 1 | value ≤ 40 | value ≥ 240 |

- Press: `next = stepValue(input.value, ±1, min, max, step)` (shared with 014) → validate →
  `updateField` → enqueue `update` (coalesced with a pending update of the same field) → redraw.
- Typed value: committed on `change`; invalid (empty, non-integer, out of range, off-step) →
  message under the stepper (`#{input}-error`, `role=alert`), `aria-invalid="true"`, value not
  stored, block keeps its last valid value; a server `invalid` reply restores the stored value.
- Starting and target tempo are independent: no cross-field validation.

## 5. Library filter state (server assigns, `PlanLive`)

| Assign | Type | Changed by |
|---|---|---|
| `q` | string ≤ 200 chars | `library_filter` (search form, debounce 200 ms), `clear_filters` |
| `category` | `Category.t() \| nil` | `library_category` (chip; `""` → nil), `clear_filters` |
| `shown_count`, `total_count`, `own_count` | integer | recomputed by `load_library/1` |
| `@streams.library` | stream of `Exercise` | reset on every filter change |

Display conditions (unchanged 005/009): empty library when `total_count == 0`; invitation when
`own_count == 0 and total_count > 0`; no-results when `total_count > 0 and shown_count == 0`.
