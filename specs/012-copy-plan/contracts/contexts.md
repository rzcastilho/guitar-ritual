# Contract: Context functions

**Feature**: `012-copy-plan` | See [data-model.md](../data-model.md) and [research.md](../research.md).

This feature exposes **no new HTTP or JSON endpoint**: the copy is a LiveView event on the
existing, signed-in-only `/gallery/plans/:key` route (see [ui-copy.md](./ui-copy.md)). The
server-side interface is the set of context functions below. Every function that touches user data
takes a `%Scope{}` first and only ever reads or writes the scope user's rows; no Repo call in these
functions is logged (`log: false`).

## 1. `GuitarRitual.Plans`

### `copy_ready_plan(scope, request_id, key, opts \\ []) :: result`

Copies the listed gallery plan `key` into the scope user's account, at most once per `request_id`,
in one transaction (research R-01–R-11).

| Argument | Type | Notes |
|---|---|---|
| `scope` | `%Scope{user: user}` | owner of the copy; nothing else identifies the account |
| `request_id` | `String.t()` | client-generated UUID; malformed → `{:invalid, %{request_id: "plan.error.change_invalid"}}` (010 rule) |
| `key` | `term()` | gallery team key from the address; any non-key value behaves as unavailable |
| `opts[:again]` | `boolean()`, default `false` | `true` only after the user confirmed "Copy again" |

Order of evaluation inside the transaction (first match wins; every non-`:ok` outcome rolls back
and writes nothing):

1. lock user row; insert ledger row (`action = "copy"`); if the id exists for this user and action
   → **replay**: `{:ok, %{plan: plan, exercises_count: k, duplicate: true}}` (or `:gone` if that
   plan was deleted since); if the id belongs to another user or action → `:gone`.
2. `{:rate_limited, minutes}` — ≥ 10 committed `copy` rows in the last 60 min; `minutes ≥ 1`.
3. `{:limit, 100}` — the user already holds 100 plans.
4. `{:error, :not_found}` — `Gallery.fetch_for_copy(key)` found nothing listed.
5. `{:already_copied, %{title: String.t()}}` — `again` is `false` and the user owns a plan with
   `origin = :gallery` and `source_key = key`.
6. copy (exercises → clips → plan → blocks; fault seams between steps) →
   `{:ok, %{plan: %Plan{active: false, origin: :gallery}, exercises_count: k, duplicate: false}}`.

Raises on database failure (the caller maps it to the "did not complete" message); the transaction
guarantees nothing remains.

### `copied_from_gallery?(scope, key) :: boolean()`

Whether the user owns a plan with `source_key = key`. Used only to label the button state in tests
and the view; the authoritative check is step 5 above.

### `Plans.Plan.copy_changeset(user_id, name, source)`

`source = %{key: String.t(), title: String.t(), author: "team"}`. Sets `origin: :gallery`,
`active: false`, `source_*`; validates `name` with the same rules as `name_changeset/2`.

### `snapshot/2` (changed)

The map gains `origin: %{key, title, author} | nil` (nil for `origin: :own`), consumed by the Plan
screen header. No other existing return shape changes.

## 2. `GuitarRitual.Plans.ReadyCopy` (new, pure — no Repo)

| Function | Contract |
|---|---|
| `assign_names(templates, taken_keys, mark)` | `templates` = `[%{id, name}]` in first-use order; `taken_keys` = `MapSet` of normalised keys the user owns; returns `%{template_id => final_name}` per data-model § 6 |
| `fit(original, suffix, max \\ 100)` | `original` shortened by whole graphemes (then right-trimmed) so `codepoints(result) ≤ max`; `suffix` intact |
| `positions(blocks)` | `blocks` with `day`, `position` → same blocks with dense `position` `0..m−1` per day, order kept |
| `distinct_templates(blocks)` | templates in first-use order `(day, position)`, each once |

## 3. `GuitarRitual.Gallery`

### `fetch_for_copy(key) :: {:ok, source} | {:error, :not_found}`

Must be called inside a transaction. Validates the key format, then reads the listed plan
`FOR SHARE` and its blocks joined to templates `FOR SHARE`. Returns

```elixir
%{
  key: String.t(), title: String.t(),
  blocks: [%{day: 1..7, position: 1..30, duration_minutes: integer, start_bpm: integer,
             target_bpm: integer, tools: [atom], template_id: Ecto.UUID.t()}],
  templates: [%{id: Ecto.UUID.t(), name: String.t(), category: atom,
                default_duration_minutes: integer, default_start_bpm: integer,
                default_target_bpm: integer, instructions: String.t()}]
}
```

Unknown, malformed or unlisted keys → `{:error, :not_found}`. Still no user write function in
`Gallery` (011 FR-011 holds).

## 4. `GuitarRitual.Exercises`

- `list_library/2`, `get_library_item/2`, `get_exercise/2`: the returned `%Exercise{}` now carries
  `source_key`, `source_title`, `source_author` (schema fields; no query change beyond the select).
- `Exercise.from_team?/1 :: boolean()` — `source_author == "team"`.
- `changeset/2` and `template_changeset/2` do **not** cast `source_*` (origin survives edits).

## 5. `GuitarRitual.Exercises.FaultInjection` (test builds only)

New seam keys: `:plan_copy_exercises`, `:plan_copy_plan`, `:plan_copy_blocks`, raised by
`maybe_fail!/1` right after each step inside `copy_ready_plan/4`.

## 6. Test-only routes (`:test_routes` builds: test and e2e)

Added to the existing `/__test__` browser scope, handled by `TestSupportController`:

| Route | Body | Effect |
|---|---|---|
| `POST /__test__/plans/fail-next-copy` | `{"step": "exercises" \| "plan" \| "blocks"}` | arms one seam; `204` |
| `POST /__test__/plans/seed-copies` | `{"count": 0..10}` | inserts `count` `copy` ledger rows dated now for the signed-in user; `204` |
