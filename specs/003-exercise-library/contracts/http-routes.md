# Contract: HTTP and LiveView routes

All routes below sit in the existing `scope "/", GuitarRitualWeb` piped through
`[:browser, :require_authenticated]`, inside `live_session :frame` with
`on_mount: [{GuitarRitualWeb.UserAuth, :require_authenticated}, GuitarRitualWeb.FrameHooks]`.
Signed-out visitors get the 002 behavior: redirect to `/?return_to=<path+query>` with the
restricted notice, and return there after sign-in. Responses are `cache-control: no-store, private`.

| Method / kind | Path | Module, action | Purpose |
|---|---|---|---|
| `live` | `/exercises` | `ExercisesLive, :index` | List, search, filter (replaces the 001 placeholder) |
| `live` | `/exercises/new` | `ExerciseEditorLive, :new` | New exercise editor |
| `live` | `/exercises/:id` | `ExerciseEditorLive, :edit` | Editor of a stored exercise |

`/exercises/new` is declared before `/exercises/:id`.

## Query parameters

| Route | Param | Values | Behavior |
|---|---|---|---|
| `/exercises` | `q` | any string (≤ 200 chars used; longer truncated) | Name search (R-04); blank → all |
| `/exercises` | `category` | one of the six values (data-model § 2) | Unknown/missing → "All categories" |
| `/exercises/new`, `/exercises/:id` | `q`, `category` | as above | Not used for loading; carried so "Back to list" returns to `/exercises?q=…&category=…` |

Search/filter changes use `push_patch(replace: true)`: the address always reflects the current
state and no history entry is added per keystroke. Links to the editor are plain `href`
(full document load, R-10).

## Outcomes

| Situation | Result |
|---|---|
| `/exercises/:id` with id missing, malformed, or another user's | 404 — the existing not-found page (identical in all three cases) |
| First save of a new exercise | `push_patch` to `/exercises/:id?<list query>` with `replace: true` |
| Delete confirmed (or exercise already gone) | `push_navigate` to `/exercises?<list query>` with a flash notice (`exercise.deleted` or `exercise.already_deleted`) |

## LiveView events (client → server)

| LiveView | Event | Params | Effect |
|---|---|---|---|
| `ExercisesLive` | `filter` | `%{"q" => q, "category" => c}` | `push_patch` with normalised params |
| `ExerciseEditorLive` | `validate` | `%{"exercise" => attrs}` | Keeps form params on the server (auto-recovery); errors not shown until a save was attempted |
| `ExerciseEditorLive` | `save` | `%{"exercise" => attrs}` | Create or update (R-05, R-06) |
| `ExerciseEditorLive` | `reload` | — | Load latest stored values (after stale warning) |
| `ExerciseEditorLive` | `overwrite` | — | Save this editor's values over the latest version |
| `ExerciseEditorLive` | `save_as_new` | — | Create from typed values (after deleted-elsewhere) |
| `ExerciseEditorLive` | `request_delete` / `cancel_delete` / `confirm_delete` | — | Two-step delete (FR-015) |

Every event re-validates the session (002 `on_mount` gate) and ownership (context).

## Test-only routes (`:test_routes` builds — test and e2e only, absent in prod)

| Method | Path | Body | Effect |
|---|---|---|---|
| `POST` | `/__test__/exercises/seed` | `count`, optional `prefix` | Inserts `count` exercises for the signed-in user (R-16) |
| `POST` | `/__test__/exercises/fail-next-save` | — | Arms `FaultInjection` (R-06) |

Both answer 404 in the production image (asserted by `production_build_test.exs`).
