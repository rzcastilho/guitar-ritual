defmodule Fretmonk.Plans.Ledger do
  @moduledoc """
  The idempotency ledger transaction shared by the plan and publication writes.

  One transaction: lock the user row, record the request id in `plan_changes`, then act. A
  repeated id returns the first outcome through the caller's replay function; an id used by
  another user or action is indistinguishable from a missing resource (`:gone`).
  """
  import Ecto.Query

  alias Fretmonk.Plans.Change
  alias Fretmonk.Repo

  # Titles and instructions are user text: nothing here is logged.
  @repo_opts [log: false]

  @doc """
  Runs `fun` at most once per `request_id` for `action`.

  `fun` returns `{:ok, payload, result}` (`result` is stored on the ledger row and handed back
  to `replay` on a repeat) or any other term, which rolls back and becomes the return value.
  `replay` is `(user_id, action, result -> payload)`; it may call `Repo.rollback/1`. A repeat
  returns the replayed payload; a first run returns `payload` with `duplicate: false`.

  Returns `{:ok, payload}`, `{:invalid, %{request_id: key}}` for a malformed id, or the
  refusal.
  """
  def run(user_id, request_id, action, fun, replay) do
    with {:ok, request_id} <- cast_request_id(request_id) do
      Repo.transaction(
        fn ->
          Repo.query!(
            "SELECT 1 FROM users WHERE id = $1 FOR UPDATE",
            [Ecto.UUID.dump!(user_id)],
            @repo_opts
          )

          case record_request(request_id, user_id, action) do
            {:duplicate, result} ->
              replay.(user_id, action, result)

            :gone ->
              Repo.rollback(:gone)

            :ok ->
              case fun.() do
                {:ok, payload, result} ->
                  Repo.update_all(
                    from(c in Change, where: c.id == ^request_id),
                    [set: [result: result]],
                    @repo_opts
                  )

                  Map.put(payload, :duplicate, false)

                refusal ->
                  Repo.rollback(refusal)
              end
          end
        end,
        @repo_opts
      )
      |> case do
        {:ok, payload} -> {:ok, payload}
        {:error, reply} -> reply
      end
    end
  end

  defp cast_request_id(value) do
    case Ecto.UUID.cast(value) do
      {:ok, id} -> {:ok, id}
      :error -> {:invalid, %{request_id: "plan.error.change_invalid"}}
    end
  end

  defp record_request(request_id, user_id, action) do
    row = %{id: request_id, user_id: user_id, action: action, inserted_at: DateTime.utc_now()}

    case Repo.insert_all(
           Change,
           [row],
           [on_conflict: :nothing, conflict_target: :id] ++ @repo_opts
         ) do
      {1, _} ->
        :ok

      {0, _} ->
        case Repo.one(
               from(c in Change,
                 where: c.id == ^request_id and c.user_id == ^user_id and c.action == ^action,
                 select: c.result
               ),
               @repo_opts
             ) do
          nil -> :gone
          result -> {:duplicate, result}
        end
    end
  end
end
