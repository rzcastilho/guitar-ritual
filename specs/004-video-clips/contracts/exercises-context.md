# Contract: `GuitarRitual.Exercises` — clip additions

Changes to the 003 context API (`specs/003-exercise-library/contracts/exercises-context.md`).
Every function still takes `%Scope{}` first and touches only the scope user's exercises; there is
no function that accepts a clip id (R-07).

| Function | Change | Returns / notes |
|---|---|---|
| `list_exercises(scope, opts)` | each `%Exercise{}` carries `clip_count` (virtual) | count of stored clips; clips themselves not loaded (R-12) |
| `get_exercise(scope, id)` | preloads `:clips` ordered by `position` | `%Exercise{clips: [%VideoClip{}]} \| nil` |
| `create_exercise(scope, attrs)` | `attrs["clips"]` (map of index → clip params, or list) creates the clips in order | `{:ok, %Exercise{clips: …}, warnings} \| {:error, changeset}`; > 20 clips → error on `:clips` (`clip.error.limit`) |
| `update_exercise(scope, id, version, attrs)` | when `attrs` has `"clips"`, the stored list is **replaced** by it in the same transaction as the other fields; absent key → clips untouched | same result shapes as 003; any version bump makes other tabs stale (R-03) |
| `delete_exercise(scope, id)` | unchanged; clips go by `ON DELETE CASCADE` | — |
| `next_default_clip_name(names, namer)` *(new, pure)* | — | `String.t()`; smallest `n ≥ 1` with `namer.(n) not in names` (data-model § 3) |

Clip params accepted per item (string or atom keys): `video_id`, `start_seconds`, `end_seconds`,
`name`, `loop`. Any other key (including `id`, `position`, `exercise_id`, `key`) is ignored.

## Pure helpers (no scope, no I/O)

| Function | Returns |
|---|---|
| `YouTubeLink.video_id(input)` | `{:ok, id} \| {:error, :required \| :not_recognized}` (R-04) |
| `YouTubeLink.watch_url(id)` | `"https://www.youtube.com/watch?v=" <> id` (only built from a valid stored id) |
| `ClipTime.parse(input)` | `{:ok, seconds} \| {:error, :format \| :too_long}` (R-08) |
| `ClipTime.format(seconds)` | `"m:ss"` with unbounded minutes |
| `ClipInput.changeset(params)` | schemaless changeset with every field error (data-model § 3) |
| `ClipInput.apply(changeset)` | `{:ok, %{video_id, start_seconds, end_seconds, name}}` (`name` may be `nil`) \| `{:error, changeset}` |

## Failure behavior

As 003: database unavailability raises and the editor rescues it ("not saved" message,
`FaultInjection` seam unchanged). Clip writes run inside the transaction Ecto opens for the
association, so a failure stores neither the exercise fields nor the clips (FR-010).

Logging: no function logs clip names, video ids or links (contracts/observability.md).
