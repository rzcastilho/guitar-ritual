defmodule Fretmonk.Moderation do
  @moduledoc """
  The team's moderation of the gallery and its permanent trail (contracts/contexts.md § 1).

  Every Repo call uses `log: false`: reasons and targets are untrusted text.
  """
  import Ecto.Query

  alias Fretmonk.Moderation.Record
  alias Fretmonk.Publications.Publication
  alias Fretmonk.Reports
  alias Fretmonk.Repo
  alias Fretmonk.Templates.TeamIdentity

  @repo_opts [log: false]
  @reason_max 500
  @page_size 100

  @type credential_kind :: :missing_credential | :invalid_credential | :revoked_credential

  @doc """
  Writes the anonymous refused record of a request whose credential was refused. `target` is
  stored only when it casts to a UUID (research R-04).
  """
  @spec record_refused(atom(), credential_kind(), term()) :: {:ok, Record.t()}
  def record_refused(action, kind, target)
      when action in [:read_reports, :withdraw, :restore, :read_records] and
             kind in [:missing_credential, :invalid_credential, :revoked_credential] do
    publication_id =
      case Ecto.UUID.cast(target) do
        {:ok, uuid} -> uuid
        :error -> nil
      end

    %{
      occurred_at: DateTime.utc_now(),
      action: action,
      outcome: :refused,
      refusal: kind,
      publication_id: publication_id
    }
    |> Record.create_changeset()
    |> Repo.insert(@repo_opts)
  end

  @doc """
  Withdraws a publication on behalf of `identity`: one transaction that locks the row, applies
  the transition (or none when already withdrawn by the team) and writes exactly one record.
  Refusals after a valid identity commit their refused record and change nothing else.
  """
  def withdraw(%TeamIdentity{} = identity, id, params),
    do: transition(identity, :withdraw, id, params)

  @doc """
  Restores a team-withdrawn publication exactly as it was (research R-05): to `published` when it
  was published before and its source plan exists, otherwise to `withdrawn_by_author`. Any other
  state is `no_change`. Not subject to the publication limit and emits no usage event.
  """
  def restore(%TeamIdentity{} = identity, id, params),
    do: transition(identity, :restore, id, params)

  @doc """
  The reports of a publication in any state, never an email, with one `read_reports` record
  (`no_change`, prior = resulting = current state) written in the same transaction.
  """
  def read_reports(%TeamIdentity{} = identity, id) do
    outcome =
      Repo.transaction(
        fn ->
          case lock_publication(id) do
            nil ->
              refuse(identity, :read_reports, id, :publication_not_found, nil)

            %Publication{} = publication ->
              {:ok, data} = Reports.for_team(publication.id)

              {:ok, record} =
                insert_record(identity, :read_reports, :no_change, %{
                  publication_id: publication.id,
                  prior_state: publication.status,
                  resulting_state: publication.status
                })

              {:done, Map.put(data, :record_id, record.id)}
          end
        end,
        @repo_opts
      )

    case outcome do
      {:ok, {:refused, error}} -> {:error, error}
      {:ok, {:done, result}} -> {:ok, result}
    end
  end

  @doc """
  Clears `reason` on the records of the user's publications (FR-021). Call inside the account
  deletion transaction, before the publications are erased and can no longer be resolved.
  """
  @spec clear_reasons_for_user!(Ecto.UUID.t()) :: non_neg_integer()
  def clear_reasons_for_user!(user_id) do
    {count, _} =
      Repo.update_all(
        from(r in Record,
          where:
            not is_nil(r.reason) and
              r.publication_id in subquery(
                from(p in Publication, where: p.user_id == ^user_id, select: p.id)
              )
        ),
        [set: [reason: nil]],
        @repo_opts
      )

    count
  end

  @doc """
  Newest-first page of records (100 per page), optionally of one `"publication_id"`, continued
  with the `"cursor"` of the previous page. A successful read writes no record.
  """
  def list_records(%TeamIdentity{} = identity, params) when is_map(params) do
    case parse_listing(params) do
      {:ok, publication_id, after_id} ->
        rows =
          Record
          |> filter_publication(publication_id)
          |> filter_after(after_id)
          |> order_by([r], desc: r.id)
          |> limit(^(@page_size + 1))
          |> Repo.all(@repo_opts)

        {page, rest} = Enum.split(rows, @page_size)
        {:ok, %{records: page, next_cursor: next_cursor(page, rest)}}

      {:error, errors} ->
        {:ok, _record} =
          insert_record(identity, :read_records, :refused, %{
            refusal: :invalid_input,
            publication_id: valid_uuid(params["publication_id"])
          })

        {:error, {:invalid_input, errors}}
    end
  end

  defp transition(identity, action, id, params) do
    outcome =
      Repo.transaction(
        fn ->
          case lock_publication(id) do
            nil ->
              refuse(identity, action, id, :publication_not_found, nil)

            %Publication{} = publication ->
              locked_transition(identity, action, publication, params)
          end
        end,
        @repo_opts
      )

    case outcome do
      {:ok, {:refused, error}} -> {:error, error}
      {:ok, {:done, result}} -> {:ok, result}
    end
  end

  # Ready-made plan keys are not UUIDs, so they are refused here as not found (research R-04).
  defp lock_publication(id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} ->
        Repo.one(from(p in Publication, where: p.id == ^uuid, lock: "FOR UPDATE"), @repo_opts)

      :error ->
        nil
    end
  end

  defp locked_transition(identity, action, publication, params) do
    case validate_reason(params) do
      {:ok, reason} ->
        apply_transition(identity, action, publication, reason)

      {:error, errors} ->
        refuse(identity, action, publication.id, :invalid_input, publication, errors)
    end
  end

  defp apply_transition(identity, :withdraw, publication, reason) do
    prior = publication.status

    {outcome, updated} =
      case prior do
        :withdrawn_by_team ->
          {:no_change, publication}

        _ ->
          changeset = Publication.team_withdraw_changeset(publication, DateTime.utc_now())
          {:changed, Repo.update!(changeset, @repo_opts)}
      end

    {:ok, record} =
      insert_record(identity, :withdraw, outcome, %{
        publication_id: publication.id,
        prior_state: prior,
        resulting_state: updated.status,
        reason: reason
      })

    {:done,
     %{
       publication: %{id: publication.id, state: updated.status},
       outcome: outcome,
       prior_state: prior,
       record_id: record.id
     }}
  end

  defp apply_transition(identity, :restore, publication, reason) do
    prior = publication.status

    {outcome, updated} =
      case prior do
        :withdrawn_by_team ->
          changeset = Publication.team_restore_changeset(publication)
          {:changed, Repo.update!(changeset, @repo_opts)}

        _ ->
          {:no_change, publication}
      end

    {:ok, record} =
      insert_record(identity, :restore, outcome, %{
        publication_id: publication.id,
        prior_state: prior,
        resulting_state: updated.status,
        reason: reason
      })

    {:done,
     %{
       publication: %{id: publication.id, state: updated.status},
       outcome: outcome,
       prior_state: prior,
       record_id: record.id
     }}
  end

  defp refuse(identity, action, target, refusal, publication, errors \\ nil) do
    {:ok, _record} =
      insert_record(identity, action, :refused, %{
        refusal: refusal,
        publication_id: valid_uuid(target),
        prior_state: publication && publication.status,
        resulting_state: publication && publication.status
      })

    case refusal do
      :publication_not_found -> {:refused, :publication_not_found}
      :invalid_input -> {:refused, {:invalid_input, errors}}
    end
  end

  defp insert_record(%TeamIdentity{id: id, label: label}, action, outcome, attrs) do
    attrs
    |> Map.merge(%{
      occurred_at: DateTime.utc_now(),
      team_identity_id: id,
      identity_label: label,
      action: action,
      outcome: outcome
    })
    |> Record.create_changeset()
    |> Repo.insert(@repo_opts)
  end

  defp valid_uuid(value) do
    case Ecto.UUID.cast(value) do
      {:ok, uuid} -> uuid
      :error -> nil
    end
  end

  defp validate_reason(params) do
    case Map.get(params, "reason") do
      nil ->
        {:ok, nil}

      reason when is_binary(reason) ->
        case String.trim(reason) do
          "" ->
            {:ok, nil}

          trimmed ->
            if String.length(trimmed) > @reason_max,
              do: {:error, [error("reason", "reason_too_long", "The reason is too long.")]},
              else: {:ok, trimmed}
        end

      _other ->
        {:error, [error("reason", "reason_invalid", "The reason must be text.")]}
    end
  end

  defp error(field, code, message), do: %{field: field, code: code, message: message}

  defp parse_listing(params) do
    publication_id = params["publication_id"]
    cursor = params["cursor"]

    errors =
      Enum.reject(
        [
          (publication_id != nil and valid_uuid(publication_id) == nil) &&
            error("publication_id", "publication_id_invalid", "The publication id is invalid."),
          (cursor != nil and decode_cursor(cursor) == :error) &&
            error("cursor", "cursor_invalid", "The cursor is invalid.")
        ],
        &(&1 in [nil, false])
      )

    case errors do
      [] ->
        {:ok, publication_id && valid_uuid(publication_id),
         cursor && elem(decode_cursor(cursor), 1)}

      errors ->
        {:error, errors}
    end
  end

  defp decode_cursor(cursor) when is_binary(cursor) do
    with {:ok, decoded} <- Base.url_decode64(cursor, padding: false),
         {id, ""} when id > 0 <- Integer.parse(decoded),
         true <- Integer.to_string(id) == decoded do
      {:ok, id}
    else
      _ -> :error
    end
  end

  defp decode_cursor(_cursor), do: :error

  defp filter_publication(query, nil), do: query
  defp filter_publication(query, id), do: where(query, [r], r.publication_id == ^id)

  defp filter_after(query, nil), do: query
  defp filter_after(query, id), do: where(query, [r], r.id < ^id)

  defp next_cursor(_page, []), do: nil

  defp next_cursor(page, _rest) do
    page
    |> List.last()
    |> Map.fetch!(:id)
    |> Integer.to_string()
    |> Base.url_encode64(padding: false)
  end
end
