# Contract — LiveView events (client ⇄ server)

Only events added or changed by this feature are listed; every other 003/004/007/009/012 event is
unchanged. All handlers run with `current_scope` and refuse data the user does not own (FR-017).

## 1. Exercise list (`ExercisesLive`)

| Event (client → server) | Payload | Reply / effect |
|---|---|---|
| `filter` (*changed*) | `%{"q" => q}` from `#exercise-filter-form` | `push_patch` to `/exercises?{q, category}` (category now taken from assigns). |
| `filter_category` (**new**) | `%{"category" => "" \| category}` | Toggle: same as current or `""` → no category; else that category (`Category.parse/1`, unknown → none). `push_patch(replace: true)`. |
| `clear_filters` (**new**) | — | `push_patch` to `/exercises`. |
| `delete_impact` (**new**, `pushEvent` with reply) | `%{"id" => uuid}` | `{:reply, %{impact: binary \| nil}}` — `nil` when N = 0 or the exercise is not the user's; else `ngettext("plan.used_in_blocks.one", …, N)`. No state change. |
| `delete_exercise` (**new**, with reply) | `%{"id" => uuid}` | `:ok` or `{:error, :not_found}` → `stream_delete_by_dom_id("exercises-#{id}")`, counts re-read, reply `%{status: "deleted", message: gettext("exercise.deleted")}`. `{:error, :template}` → `%{status: "refused"}`, nothing deleted. DB error (or armed `:exercise_delete` seam) → `%{status: "failed", message: gettext("exercises.delete_failed")}`, row kept. Logs `exercise.delete_failed` with exception module only (no content, Principle IV). |
| `retry_load` (*kept*) | — | unchanged |

Server → client: `exercises:loaded` (*kept*).

## 2. Exercise editor (`ExerciseEditorLive`)

| Event | Payload | Reply / effect |
|---|---|---|
| `delete_impact` (**new**) | `%{}` (id from assigns) | as § 1, for the stored own exercise. |
| `delete_exercise` (**new**) | `%{}` | success/not-found → `put_flash(:info, "Exercício excluído." \| already-deleted copy)` + `push_navigate` to `/exercises?{q,category}`, reply `%{status: "deleted"}`; DB error → `%{status: "failed", message: …}`; template → refused (existing read-only flash). |
| `request_delete`, `cancel_delete`, `confirm_delete` | — | **removed**. |
| `toggle_clip_loop` (**new**) | `%{"key" => key}` | Flips `loop` of that draft clip; unknown key ignored. |
| `add_clip` (*changed*) | `%{"clip" => params}` | On error also assigns `clip_alert` (messages copied into `#clip-alert`). |
| `validate`, `save`, `recover`, `validate_clip`, `remove_clip`, `reload`, `overwrite`, `save_as_new` | | unchanged (`validate` still syncs loop flags from the hidden inputs). |

Server → client (*kept*): `exercise:save_result` (`saved`/`failed`/`invalid`/`stale`/
`deleted_elsewhere`), `exercise:focus_invalid`, `exercise:open_dialog` (stale only), `clip:focus`,
`clip:focus_invalid`.

## 3. Client-only behavior (no server event)

| Trigger | Module | Effect |
|---|---|---|
| `[data-stepper-step]` click | `exercise_editor.ts` | `stepValue` → input value → `input` event (→ `validate`, summary, dirty check); −/+ disabled at limits. |
| first press on `[data-two-press-delete]` | `two_press_delete.ts` | arm + `delete_impact`; reverts on Escape / focusout / outside pointerdown / other arm; 10 s reply timeout → failed. |
| clip row mutation | `clip_preview.ts` | rebuild selector; cue first clip; never touches the form. |
| form input after "saved" | `exercise_editor.ts` | `SaveIndicator.clear()`. |

## 4. Test-only route

`POST /__test__/exercises/fail-next-delete` (compiled only with `:test_routes`): arms
`FaultInjection.fail_next!(:exercise_delete)`; the next `delete_exercise` (list or editor) replies
`failed`.
