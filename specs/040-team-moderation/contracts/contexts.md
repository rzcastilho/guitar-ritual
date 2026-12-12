# Contract: Contexts and Server Modules

**Feature**: `040-team-moderation` | Data: [../data-model.md](../data-model.md) | Decisions:
[../research.md](../research.md)

Every Repo call in these modules uses `log: false` (reasons, comments and titles are untrusted
text).

## 1. `Fretmonk.Moderation` (new, `lib/fretmonk/moderation.ex`)

```elixir
@type identity :: Fretmonk.Templates.TeamIdentity.t()
@type state :: :published | :withdrawn_by_author | :withdrawn_by_team
@type op_result ::
        {:ok, %{publication: %{id: Ecto.UUID.t(), state: state()},
                outcome: :changed | :no_change, prior_state: state(), record_id: pos_integer()}}
        | {:error, :publication_not_found}
        | {:error, {:invalid_input, [%{field: String.t(), code: String.t(), message: String.t()}]}}

@spec withdraw(identity(), term(), map()) :: op_result()
@spec restore(identity(), term(), map()) :: op_result()
```

- One `Repo.transaction/1`: cast id → `SELECT … FROM publications WHERE id = $1 FOR UPDATE` →
  validate `params["reason"]` → apply `Publication.team_withdraw_changeset/2` or
  `team_restore_changeset/1` (or nothing) → insert one `Record`. Refusals after a valid identity
  (`publication_not_found`, `invalid_input`) insert their refused record and commit no other change.
- Lock: the publication row only (R-06).

```elixir
@spec read_reports(identity(), term()) ::
        {:ok, %{publication: map(), reports: [map()], record_id: pos_integer()}}
        | {:error, :publication_not_found}
```

- Delegates the read to `Fretmonk.Reports.for_team/1` and inserts the `read_reports` record in the
  same transaction.

```elixir
@spec list_records(identity(), map()) ::
        {:ok, %{records: [Record.t()], next_cursor: String.t() | nil}}
        | {:error, {:invalid_input, [map()]}}
```

- Newest first, page size 100 (fetch 101 to know whether a next page exists); `cursor` is
  `Base.url_encode64(Integer.to_string(last_id), padding: false)`; filter by `publication_id`.

```elixir
@spec record_refused(atom(), atom(), term()) :: {:ok, Record.t()}
```

- `record_refused(action, kind, target)` — writes an anonymous refused record for the plug
  callback. `kind` ∈ `:missing_credential | :invalid_credential | :revoked_credential`. `target` is
  stored only when it casts to a UUID.

```elixir
@spec clear_reasons_for_user!(Ecto.UUID.t()) :: non_neg_integer()
```

- Sets `reason = NULL` on records whose `publication_id` belongs to the user's publications. Called
  by `Accounts.delete_account/1` and `Accounts.delete_own_account/1` inside their transactions,
  immediately before `Publications.erase_for_user!/1` (R-09).

## 2. `Fretmonk.Moderation.Record` (new, `lib/fretmonk/moderation/record.ex`)

Schema of `moderation_records`; `create_changeset/1` from a programmatic map; no update
changeset. Enum fields: `action`, `outcome`, `refusal`, `prior_state`, `resulting_state`.

## 3. `Fretmonk.Templates` (changed)

```elixir
@spec identify(term()) ::
        {:ok, TeamIdentity.t()}
        | {:error, :missing_credential | :invalid_credential | :revoked_credential}
```

- Takes the raw `authorization` header values list (`[String.t()]`). R-03 classification.
- `authenticate/1` keeps its signature and results (`{:ok, identity} | :error`) for existing
  callers.

## 4. `Fretmonk.Publications` (changed)

- `publish_state/2`, `marks/1`: `changed?` is computed for `:published` and `:withdrawn_by_team`
  rows. For `:withdrawn_by_team` it means "publish may be offered" (R-07).
- `preview/3`, `publish/4`: a `:withdrawn_by_team` row is a valid publish target only when the
  freshly built (under lock, for `publish/4`) normalized document differs from
  `publication.content`; otherwise `{:error, :withdrawn_by_team}` with nothing written.
  Republishing reuses the row (same id), new snapshot, `published_at = now`, clears
  `withdrawn_at` and `team_prior_status`; the publish rate limit applies.
- `update_publication/4` (`{:not_published, :withdrawn_by_team}`) and `withdraw/3` (`:not_found`)
  behaviour unchanged and now covered by tests.
- `withdraw_for_plan_deletion!/1` unchanged (touches only `:published` rows), so a
  `:withdrawn_by_team` publication keeps its status when its plan is deleted (FR-022).

## 5. `Fretmonk.Publications.Publication` (changed)

New field `team_prior_status`; new `team_withdraw_changeset/2`, `team_restore_changeset/1`;
`republish_changeset/3` clears `team_prior_status`; check constraints mapped with
`check_constraint/3`.

## 6. `Fretmonk.Reports` (changed)

```elixir
@spec for_team(Ecto.UUID.t()) :: {:ok, %{publication: map(), reports: [map()]}} | :not_found
```

Selects explicit columns only (no email); reporter `nil` → `%{account_id: nil, display_name:
"deleted account"}`; oldest first. `Reports.submit/4` is unchanged (still refuses non-published
publications).

## 7. `Fretmonk.Accounts` (changed)

Both deletion transactions call `Moderation.clear_reasons_for_user!/1` before
`Publications.erase_for_user!/1`.

## 8. Web layer

| Module | Change |
|---|---|
| `FretmonkWeb.TeamAuth` | optional `on_refused: {mod, fun}`; uses `Templates.identify/1`; same 401 body and `cache-control: no-store` |
| `FretmonkWeb.Router` | pipeline `:team_moderation`; in `scope "/team"`: `get "/publications/:id/reports"`, `post "/publications/:id/withdraw"`, `post "/publications/:id/restore"`, `get "/moderation/records"`, all `TeamModerationController`, `log: false` |
| `FretmonkWeb.TeamModerationController` (new) | `reports/2`, `withdraw/2`, `restore/2`, `records/2`, `record_refused/2` (maps `phoenix_action` → `:read_reports | :withdraw | :restore | :read_records`); rescues DB unavailability → `503` like `TeamMetricsController` |
| `FretmonkWeb.TeamModerationJSON` (new) | bodies of contracts/team-moderation-api.md; ISO 8601 UTC with microseconds |
| `FretmonkWeb.PlanComponents.plan_header/1` | team-withdrawn notice and conditional publish action (contracts/ui.md § 1) |
| `FretmonkWeb.PlansLive` | "Withdrawn by the team" tag (contracts/ui.md § 2) |
| `FretmonkWeb.PublishPlanLive` | mount accepts `status: :withdrawn_by_team, changed?: true` for `:new` |

## 9. Test support

- `test/support/moderation_fixtures.ex` (new): `team_identity_fixture/1` returning
  `{identity, token}`, `team_withdrawn_publication_fixture/1`.
- No new test-only HTTP route: Playwright calls the real `/team/...` endpoints with a token from the
  existing `POST /__test__/team/identities` and revokes with `POST /__test__/team/identities/revoke`.
