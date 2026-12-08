# Contract: routes and LiveView events (004 additions)

No new public routes: clips are edited inside the 003 editor (`/exercises/new`,
`/exercises/:id`, `ExerciseEditorLive`) and counted on `/exercises` (`ExercisesLive`). Signed-out,
missing and foreign ids behave exactly as in 003 (identical 404 / sign-in redirect).

## LiveView events — `ExerciseEditorLive` (client → server)

| Event | Source | Params | Effect |
|---|---|---|---|
| `validate` (changed) | `#exercise-form` `phx-change` | `%{"exercise" => %{…, "clips" => %{"0" => %{"key", "loop", …}}}}` | 003 behavior + sync each `@clips` item's `loop` by `key`; never adds/drops clips |
| `recover` *(new)* | `#exercise-form` `phx-auto-recover` | same as `validate` | rebuild fields **and** `@clips` from params (missing `clips` → `[]`), restart lookups |
| `save` (changed) | `#exercise-form` `phx-submit` | same; missing `clips` normalised to `%{}` | full save incl. clip list (replace-all) |
| `overwrite`, `save_as_new` (changed) | stale / deleted-elsewhere actions | — | use `last_params`, which now include clips |
| `reload` (changed) | stale dialog | — | replaces fields and `@clips` from the stored exercise; restarts lookups |
| `validate_clip` *(new)* | `#clip-form` `phx-change` | `%{"clip" => %{"url", "start", "end", "name"}}` | keeps values; errors shown only after an add attempt |
| `add_clip` *(new)* | `#clip-form` `phx-submit` | same | refused → errors + `clip:focus_invalid`; at 20 clips → refused (`clip.limit_reached`); ok → append to `@clips` with default name if needed, `status: :pending`, `start_async({:lookup, video_id})`, reset clip form, announce "Clip added", push `clip:focus` `%{id: "clip_url"}` |
| `remove_clip` *(new)* | Remove button `phx-click` | `%{"key" => key}` | drop the item (unknown key → no-op), announce "Clip removed: NAME", push `clip:focus` with next/previous remove button id or `clip_url` |

## Server → client pushes

| Event | Payload | Hook behavior |
|---|---|---|
| `clip:focus` | `%{id: dom_id}` | focus that element on the next animation frame |
| `clip:focus_invalid` | `%{}` | focus first `[aria-invalid="true"]` inside `#clip-fields` |

## Async results

`handle_async({:lookup, video_id}, {:ok, result}, socket)` updates `status`/`title` of every
`@clips` item with that `video_id`; `{:exit, _}` → `:unknown`. Results for ids no longer in the
list are dropped.

## Test-only routes (`:test_routes` builds — test and e2e; absent in prod)

| Route | Response |
|---|---|
| `GET /__test__/youtube/oembed?url=…` | by video id in `url`: `unavail0001` → 401, `missing0001` → 404, `brokenx0001` → 500, `slowvid0001` → waits 5 s then 200, any other valid id → 200 `{"title": "Test video <id>", "thumbnail_url": "…"}`; invalid → 400 |
| `GET /__test__/youtube/thumb/:id/mqdefault.jpg` | 200 `image/png` (1×1 neutral pixel) |

`test/guitar_ritual/production_build_test.exs` asserts both are absent from the prod router.
