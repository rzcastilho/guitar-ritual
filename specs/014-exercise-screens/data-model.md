# Data Model: Exercise List and Editor Screens

**Feature**: `014-exercise-screens` | **Date**: 2026-12-09

This feature is presentation work over the stored data of 003 (exercises), 004 (video clips),
005 (plan blocks) and 009 (team templates). **No table, column, index or migration changes.**
What follows is (1) the stored entities as the screens read them, (2) the view state the screens
hold, and (3) the client-side state machines added here.

## 1. Stored entities (unchanged, read-only reference)

### Exercise — `GuitarRitual.Exercises.Exercise` (`exercises`)

| Field | Type | Rule shown on screen |
|---|---|---|
| `id` | UUID | Row DOM id `exercises-{id}`; editor address `/exercises/:id`. |
| `user_id` | FK or `nil` | `nil` + team flag = template; ownership checked on every call (FR-017). |
| `name` | string, 1–100, trimmed | Required: `editor.error.name` "Give the exercise a name before saving." below the field. |
| `category` | enum (`Category.all/0`: warm_up, technique, theory, ear_training, improvisation, repertoire) | Required; shown as dot (`Category.css_token/1`) + name (`Category.label/1`), never color alone. |
| `default_duration_minutes` | integer in `5..120//5` | Stepper, step 5. |
| `default_start_bpm` | integer 40–240 | Stepper, step 1; may exceed the target (003). |
| `default_target_bpm` | integer 40–240 | Stepper, step 1. |
| `instructions` | text, optional | Textarea; rendered escaped. |
| `lock_version` | integer | Stale-save detection (003), unchanged. |
| `clips` | has_many `VideoClip`, ordered | Draft list in the editor. |
| `clip_count` | virtual, loaded by `list_library/2` | Row column 3: "1 vídeo" / "N vídeos" / "Só instruções". |

`Exercise.origin/1` → `:own | :template` drives the row actions (own: Edit + Delete; template:
Customize only).

### VideoClip — `GuitarRitual.Exercises.VideoClip` (`video_clips`)

| Field | Type | Rule |
|---|---|---|
| `video_id` | 11-char YouTube id | Thumbnail, canonical link text `youtube.com/watch?v={id}`. |
| `start_seconds` / `end_seconds` | integers, `0 ≤ start < end ≤ 43_200` (720:00) | Range "m:ss – m:ss" + "{length} long". Error `editor.video.error.order` when end ≤ start; `.time` for malformed times. |
| `name` | string ≤ 100 | Defaults to "Trecho {number}" (`clip.default_name`). |
| `loop` | boolean | Row "Loop clip" chip (draft value). |
| position | integer | List order = selector order. |

At most 20 clips per exercise (`clip.limit_reached`).

### Plan block — `GuitarRitual.Plans.Block` (read for impact only)

`Plans.count_blocks_using_exercise(scope, exercise_id)` → N. Deleting the exercise removes the
exercise and every block that uses it in one transaction (005 FR-018, existing).

## 2. Server view state (LiveView assigns)

### `ExercisesLive`

| Assign | Type | Change in this feature |
|---|---|---|
| `q` | string ≤ 200 | unchanged (address `q`). |
| `category` | `Category.t() \| nil` | Now set by `filter_category` chip events; still from the address `category`. |
| `shown_count`, `total_count`, `own_count` | integers | Also updated after `delete_exercise` (shown − 1; totals re-read with `library_counts/1`). |
| `load_failed?` | boolean | unchanged. |
| `streams.exercises` | stream of `Exercise` with `clip_count` | Item removed with `stream_delete_by_dom_id/3` on delete. |

Derived render state (no assign): list page state =

| Condition | Rendered |
|---|---|
| `load_failed?` | load-failure block (012) |
| `total_count == 0` | `#exercises-empty` (empty library) |
| `total_count > 0 and shown_count == 0` | `#exercises-no-results` (catalog sentence + Clear) |
| `own_count == 0 and total_count > 0` | rows (templates) + `#exercises-invitation` |
| otherwise | rows |

### `ExerciseEditorLive`

| Assign | Change |
|---|---|
| `confirm` | Values `:stale`, `:deleted_elsewhere`, `nil`; `:delete` is removed (dialog gone). |
| `block_count` | Removed (the impact is returned in the `delete_impact` reply). |
| `clips` | Draft clip maps `%{key, video_id, start_seconds, end_seconds, name, loop, status, title}`; `loop` now also flipped by `toggle_clip_loop`. |
| `clip_form` | Unchanged shape; errors now carry the design fix-it messages. |
| `clip_alert` | **New**: list of error messages copied into `#clip-alert` after a failed add; cleared on the next `validate_clip`/`add_clip`. |

## 3. Client state (no persistence)

### Two-press delete button (`assets/js/two_press_delete.ts`)

```text
            press                    impact reply
  idle ───────────────▶ armed(wait) ─────────────▶ armed(ready)
   ▲   ◀── Escape / focusout / pointerdown outside / other button armed ──┘
   │                                                     │ press
   │                                                     ▼
   │  failed (reply "failed", offline, 10 s timeout)  deleting
   └──────────────────────────────────────────────────── │
                                                         │ reply "deleted"
                                                         ▼
                                                       gone (row removed, focus moved)
```

| State | `data-state` | Visible label | `aria-label` | Notes |
|---|---|---|---|---|
| idle | `idle` | Delete (outline) | `Excluir {name}` | |
| armed(wait) | `armed` | Confirm deletion (danger) | `Confirmar exclusão de {name}` | Second press ignored until the impact reply. |
| armed(ready) | `armed` | same | same | Impact text shown and linked by `aria-describedby` when N ≥ 1. |
| deleting | `deleting` | same, `aria-disabled="true"` | same | No further presses. |
| failed → idle | `idle` | Delete | `Excluir {name}` | In-row alert `exercises.delete_failed`. |

Invariant: at most one button per screen is not `idle`.

### Stepper value (`stepValue` in `assets/js/exercise_editor.ts`)

`stepValue(raw: string, dir: -1 | 1, {min, max, step}) → number`

- valid on-step value v → `clamp(v + dir·step)`;
- off-step or out-of-range number → next value of the grid `min + k·step` strictly in `dir`,
  clamped to `[min, max]`;
- empty or non-numeric → `min` for either direction (so a press always yields a valid value).

The `−` button is disabled when the parsed value ≤ min, `+` when ≥ max.

### Clip preview (`assets/js/clip_preview.ts`)

| Field | Meaning |
|---|---|
| `clips: Clip[]` | Rebuilt from `.clip-row` hidden inputs on each DOM mutation (includes unsaved clips). |
| `selectedKey` | First clip by default; follows selector presses; reset to first remaining on removal. |
| `loaded: boolean` | False until the first play or pick; while false the controller is only `cue`d. |
| player `loop`, `rate` | Controller state only; start from the clip's draft `loop` and 1×; never written to the form. |

### Save indicator (`assets/js/states/save_indicator.ts`)

New option on `saved({sticky, link})`: with `sticky: true` the "saved" state has no 3 s timer and
renders the link; it ends on `clear()` (called by the editor hook on the next form input), on
`saving()` or on `notSaved()`.
