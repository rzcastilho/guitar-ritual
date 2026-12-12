# Contract: server contexts (037)

Elixir functions the LiveViews call. Every function takes `%Scope{}` first; ids that are
malformed, missing or belong to another user are indistinguishable (`:not_found`). Every Repo call
uses `log: false` (titles, descriptions and instructions are user text).

## 1. `Fretmonk.Publications`

### `publish_state(scope, plan_id) :: {:ok, %{block_count: n, publication_id: id | nil}} | :not_found`

What the Plan screen needs to decide between "Publish to gallery", the disabled action and the
"Published" mark.

### `change_form(scope, plan_id, params \\ %{}) :: {:ok, Ecto.Changeset.t()} | :not_found`

`PublishForm` changeset (data-model § 6). Title prefilled with the plan name when `params` is
empty. Validation only; writes nothing.

### `preview(scope, plan_id, form_params) :: {:ok, preview} | {:invalid, changeset} | {:error, reason}`

- `preview` = `%{form: validated values, author_name: name, detail: <publication detail map,
  data-model § 8>, digest: base64 string}`.
- `reason` ∈ `:not_found | :no_blocks | {:invalid_media, exercise_name} | {:already_published, id}`.
- Reads only.

### `publish(scope, request_id, plan_id, %{form: params, digest: digest}) :: result`

One transaction under ledger action `"publish"` (research R-06): lock user row → record
`request_id` → lock plan `FOR UPDATE` (owner only) → check already published → check rate → build
snapshot (exercises `FOR SHARE`) → compare digest → insert.

| Result | Meaning | Written |
|---|---|---|
| `{:ok, %{publication: p, duplicate: false}}` | created | publication + ledger row |
| `{:ok, %{publication: p, duplicate: true}}` | same `request_id` already succeeded | nothing |
| `{:invalid, changeset}` | form invalid or tampered level/topics | nothing |
| `{:error, :no_blocks}` | plan empty at confirm time | nothing |
| `{:error, {:invalid_media, name}}` | an address fails re-validation | nothing |
| `{:changed, preview}` | digest mismatch; fresh preview returned | nothing |
| `{:rate_limited, {:minutes, n} \| {:hours, n}}` | 5 publications in the last 24 h | nothing |
| `{:already_published, publication_id}` | plan has a live publication | nothing |
| `:not_found` / `:gone` | foreign/missing plan; request id used by another user or action | nothing |
| `:failed` | database error, rolled back | nothing |

Constants: `@publish_rate_max 5`, `@publish_rate_window_s 86_400`.

### `erase_for_user!(user_id) :: non_neg_integer()`

Deletes the user's publications. Called only by `Accounts.delete_own_account/1` inside its
transaction, before the `users` delete.

## 2. `Fretmonk.Publications.Snapshot` (pure)

- `build(plan_rows, exercise_rows) :: {:ok, document} | {:error, :no_blocks | {:invalid_media, name}}`
- `digest(document, form_values) :: binary()` — SHA-256, deterministic term encoding.
- `detail(document) :: map()` — the read model of data-model § 8 (blocks with exercise name and
  category, exercises with material counts, `totals` via `Plans.totals/1`).

## 3. `Fretmonk.Gallery` (read-only additions)

- `parse_filters/1` / `filters_to_params/1`: new key `source` ∈ `"team" | "community" | nil`.
- `list_plans/3`, `count_plans/2`, `any_plans?/1`: include live publications (union, research
  R-08); cards per data-model § 8. Order `published_at DESC, title_key, kind, id`.
- `get_publication(scope, id) :: {:ok, detail} | {:error, :not_found}`.
- `get_publication_exercise(scope, id, ref) :: {:ok, %{plan: %{id, title}, template: map}} | {:error, :not_found}`
  — same shape `exercise_view/1` consumes, with clips and audio from the document.
- `fetch_publication_for_copy(id) :: {:ok, %{id, title, author_name, blocks, exercises}} | {:error, :not_found}`
  — called inside the copy transaction; locks the row `FOR SHARE`.

No function in this module writes user content (011 FR-011 invariant kept).

## 4. `Fretmonk.Plans`

### `copy_publication(scope, request_id, publication_id, opts \\ []) :: result`

Same results as `copy_ready_plan/4` (`{:ok, %{plan, exercises_count, duplicate}}`,
`{:already_copied, %{title}}` unless `again: true`, `{:error, :not_found}`,
`{:rate_limited, minutes}`, `{:limit, max}`, `{:invalid, errors}`, `:gone`, `:failed`). Ledger
action `"copy"` (shared rate limit). The copy is inactive, `origin: :community`, `source_key` =
publication id, `source_title` = publication title, `source_author` = author display name now.
Duplicate exercise names get `plan.copy.community_mark`.

### `Fretmonk.Plans.Ledger.run(user_id, request_id, action, fun, replay)` (extracted)

The former private `with_request/4` + `record_request/3`, unchanged semantics; `Plans` keeps its
replays and passes them in.

## 5. `Fretmonk.Accounts`

`delete_own_account/1`: calls `Publications.erase_for_user!/1` after locking the user row and
before deleting it. Return values unchanged.
