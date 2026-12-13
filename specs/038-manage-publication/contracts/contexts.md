# Contract: context functions (038)

Every function takes a `%Fretmonk.Accounts.Scope{}` first unless noted. A plan id that is
malformed, missing or another user's is `:not_found` with nothing written (FR-015). All Repo
calls use `log: false` (user text).

## 1. `Fretmonk.Publications` (changed)

### `publish_state(scope, plan_id)` — changed

```elixir
{:ok, %{block_count: non_neg_integer(), publication_id: Ecto.UUID.t() | nil,
        status: nil | :published | :withdrawn_by_author | :withdrawn_by_team,
        changed?: boolean()}} | :not_found
```

`changed?` is computed only for `:published` (research R-04); otherwise `false`.

### `marks(scope)` — new

```elixir
%{Ecto.UUID.t() => %{status: atom(), changed?: boolean()}}
```

Every plan of the user that has a publication, any state. Fixed query count (R-05).

### `change_form(scope, plan_id, params \\ %{})` — changed

Prefill: the existing publication's title, description, level and topics when the plan has a
publication; otherwise the plan name as title (037). Returns `{:ok, changeset} | :not_found`.

### `preview(scope, plan_id, form_params)` — changed

Allowed when the plan has no publication or it is `:withdrawn_by_author` (republish).
Errors add `{:error, :withdrawn_by_team}`. Otherwise as 037.

### `preview_update(scope, plan_id, form_params)` — new

```elixir
{:ok, %{form, author_name, detail, digest}} | {:invalid, Changeset.t()}
| {:error, :not_found | :no_blocks | {:invalid_media, String.t()} | {:not_published, atom()}}
```

Same map as `preview/3` (same builder, same digest). Writes nothing.

### `publish(scope, request_id, plan_id, %{form: map, digest: b64})` — changed

Ledger action `"publish"`, rate limited. If the plan's publication is `:withdrawn_by_author`,
the same row is returned to `:published` (`republish_changeset/3`: new content, form values,
`published_at = now`, `withdrawn_at = nil`). `:withdrawn_by_team` → `{:error, :withdrawn_by_team}`.
All 037 results unchanged.

### `update_publication(scope, request_id, plan_id, %{form: map, digest: b64})` — new

Ledger action `"update_publication"`; never rate limited (FR-009).

```elixir
{:ok, %{publication: Publication.t(), unchanged?: boolean(), duplicate: boolean()}}
| {:invalid, Changeset.t()}
| {:error, :no_blocks | {:invalid_media, String.t()}}
| {:changed, preview_map}
| {:not_published, :withdrawn_by_author | :withdrawn_by_team}
| :not_found | :gone | :failed
```

Order inside the transaction: lock plan `FOR UPDATE` → lock publication `FOR UPDATE` → status
check → form → build document (exercises `FOR SHARE`) → digest check → update. Keeps
`published_at`; sets `updated_at`. Same `request_id` replayed or concurrent → one update, the
others get the stored outcome with `duplicate: true`.

### `withdraw(scope, request_id, plan_id)` — new

Ledger action `"withdraw_publication"`.

```elixir
{:ok, %{publication_id: Ecto.UUID.t(), already_withdrawn?: boolean(), duplicate: boolean()}}
| :not_found | :gone | :failed
```

`:published` → `:withdrawn_by_author`, `withdrawn_at = now`, content kept. Already
`:withdrawn_by_author` → `already_withdrawn?: true`, nothing written. `:withdrawn_by_team` or no
publication → `:not_found`.

### `withdraw_for_plan_deletion!(plan_id)` — new, internal

For `Plans.delete_plan/3` only, called inside its transaction before the plan row is deleted.
Withdraws the plan's publication if and only if it is `:published`; returns the number of rows
changed (0 or 1). No scope: the caller has already checked ownership.

### `erase_for_user!(user_id)` — unchanged

Deletes the user's publications in every state (account deletion).

## 2. `Fretmonk.Gallery` (changed)

`list/3`, `count/2`, `any_plans?/1`, `get_publication/2`, `get_publication_exercise/3`,
`fetch_publication_for_copy/1`: publications with `status != :published` are invisible; ids of
withdrawn publications return `{:error, :not_found}`. No signature change.

## 3. `Fretmonk.Plans` (changed)

### `delete_plan(scope, request_id, plan_id)`

Unchanged signature and results. Inside the same ledger transaction, before deleting the plan:
`Publications.withdraw_for_plan_deletion!(plan.id)` (all or nothing, FR-014).

### `copy_publication(scope, request_id, publication_id, opts)`

Unchanged; a withdrawn publication now yields `{:error, :not_found}` via
`Gallery.fetch_publication_for_copy/1` (FR-012).

### `list_plan_rows(scope)`

Unchanged; `PlansLive` merges `Publications.marks/1` into the rows.
