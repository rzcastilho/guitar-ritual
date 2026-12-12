defmodule Fretmonk.Publications do
  @moduledoc """
  Publishing a plan to the community gallery (contracts/contexts.md § 1).

  Every function takes a `%Scope{}` first. A plan id that is malformed, missing or someone
  else's is `:not_found`. The published document is a frozen snapshot built by
  `Fretmonk.Publications.Snapshot`; nothing here reads block notes, tempo history or sessions
  into it. Every Repo call uses `log: false`: titles and instructions are user text.
  """
  import Ecto.Query

  alias Ecto.Changeset
  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Clock
  alias Fretmonk.Exercises.Exercise
  alias Fretmonk.{Languages, Repo, Templates}
  alias Fretmonk.Plans.{Block, Change, Ledger, Plan}
  alias Fretmonk.Publications.{Publication, PublishForm, Snapshot}

  @publish_rate_max 5
  @publish_rate_window_s 86_400

  @repo_opts [log: false]

  @doc """
  What the Plan screen needs to choose between "Publish to gallery", the disabled action and
  the "Published" mark.
  """
  @spec publish_state(Scope.t(), term()) ::
          {:ok, %{block_count: non_neg_integer(), publication_id: Ecto.UUID.t() | nil}}
          | :not_found
  def publish_state(%Scope{} = scope, plan_id) do
    case owned_plan(scope, plan_id) do
      nil ->
        :not_found

      %Plan{id: id} ->
        count =
          Repo.aggregate(from(b in Block, where: b.plan_id == ^id), :count, :id, @repo_opts)

        {:ok, %{block_count: count, publication_id: publication_id(id)}}
    end
  end

  @doc """
  The form changeset for `plan_id`. The title is prefilled with the plan name. Validation
  only; nothing is written.
  """
  @spec change_form(Scope.t(), term(), map()) :: {:ok, Changeset.t()} | :not_found
  def change_form(%Scope{} = scope, plan_id, params \\ %{}) do
    case owned_plan(scope, plan_id) do
      nil -> :not_found
      %Plan{name: name} -> {:ok, PublishForm.changeset(%PublishForm{title: name}, params)}
    end
  end

  @doc """
  Validates the form and builds exactly what would be published, writing nothing.

  `{:ok, %{form, author_name, detail, digest}}` (the digest is base64), `{:invalid, changeset}`
  or `{:error, reason}` with `reason` one of `:not_found`, `:no_blocks`,
  `{:invalid_media, exercise_name}` or `{:already_published, publication_id}`.
  """
  @spec preview(Scope.t(), term(), map()) ::
          {:ok, map()} | {:invalid, Changeset.t()} | {:error, term()}
  def preview(%Scope{} = scope, plan_id, form_params) do
    with %Plan{} = plan <- owned_plan(scope, plan_id) || {:error, :not_found},
         :ok <- not_published(plan),
         {:ok, form} <- validate_form(plan, form_params),
         {:ok, document} <- build_document(scope, plan, false) do
      {:ok, preview_map(scope, form, document)}
    end
  end

  @doc """
  Publishes `plan_id` at most once per `request_id` (research R-06): one transaction that
  locks the user, records the request id, locks the plan, builds the snapshot and compares its
  digest with the one the owner previewed.

  Returns `{:ok, %{publication: p, duplicate: boolean}}`, `{:invalid, changeset}`,
  `{:error, :no_blocks | {:invalid_media, name}}`, `{:changed, preview}`,
  `{:already_published, publication_id}`, `:not_found`, `:gone` or `:failed`.
  """
  @spec publish(Scope.t(), term(), term(), %{form: map(), digest: term()}) :: term()
  def publish(%Scope{user: user} = scope, request_id, plan_id, %{form: params, digest: digest}) do
    Ledger.run(
      user.id,
      request_id,
      "publish",
      fn -> publish_locked(scope, request_id, plan_id, params, digest) end,
      &replay/3
    )
  rescue
    # The transaction has rolled back: nothing was written and the id may be retried.
    _error -> :failed
  end

  @doc "Deletes the user's publications; for `Accounts.delete_own_account/1` only."
  @spec erase_for_user!(Ecto.UUID.t()) :: non_neg_integer()
  def erase_for_user!(user_id) do
    {count, _} =
      Repo.delete_all(from(p in Publication, where: p.user_id == ^user_id), @repo_opts)

    count
  end

  # -- the locked part of `publish/4` ------------------------------------------------------

  defp publish_locked(scope, request_id, plan_id, params, digest) do
    with {:ok, plan} <- lock_plan(scope.user.id, plan_id),
         :ok <- refuse_published(plan),
         :ok <- check_publish_rate(scope.user.id, request_id),
         {:ok, form} <- validate_form(plan, params),
         {:ok, document} <- build_document(scope, plan, true),
         :ok <- same_digest(scope, form, document, digest),
         {:ok, publication} <- insert(scope.user.id, plan, form, document) do
      {:ok, %{publication: publication}, %{publication_id: publication.id}}
    end
  end

  # At most @publish_rate_max committed `publish` ledger rows per @publish_rate_window_s (R-06).
  # Refusals roll back, so only successful publications count; the user-row lock serialises this.
  defp check_publish_rate(user_id, request_id) do
    now = Clock.utc_now()
    since = DateTime.add(now, -@publish_rate_window_s, :second)

    {count, oldest} =
      Repo.one(
        from(c in Change,
          where:
            c.user_id == ^user_id and c.action == "publish" and c.inserted_at > ^since and
              c.id != ^request_id,
          select: {count(c.id), min(c.inserted_at)}
        ),
        @repo_opts
      )

    if count >= @publish_rate_max do
      free_at =
        oldest |> DateTime.truncate(:second) |> DateTime.add(@publish_rate_window_s, :second)

      {:rate_limited, wait(DateTime.diff(free_at, now, :millisecond))}
    else
      :ok
    end
  end

  defp wait(milliseconds) do
    minutes = max(1, ceil(milliseconds / 60_000))
    if minutes < 60, do: {:minutes, minutes}, else: {:hours, ceil(minutes / 60)}
  end

  defp lock_plan(user_id, plan_id) do
    with {:ok, id} <- Ecto.UUID.cast(plan_id),
         %Plan{} = plan <-
           Repo.one(
             from(p in Plan, where: p.id == ^id and p.user_id == ^user_id, lock: "FOR UPDATE"),
             @repo_opts
           ) do
      {:ok, plan}
    else
      _ -> :not_found
    end
  end

  defp same_digest(scope, form, document, digest) do
    expected = Snapshot.digest(document, form)

    case Base.decode64(to_string(digest)) do
      {:ok, ^expected} -> :ok
      _ -> {:changed, preview_map(scope, form, document)}
    end
  end

  defp insert(user_id, %Plan{id: plan_id}, form, document) do
    attrs =
      form
      |> Map.merge(Snapshot.summary(document))
      |> Map.merge(%{content: document, content_digest: Snapshot.digest(document, form)})

    case Repo.insert(Publication.create_changeset(user_id, plan_id, attrs), @repo_opts) do
      {:ok, publication} ->
        {:ok, publication}

      {:error, %Changeset{} = changeset} ->
        if Keyword.has_key?(changeset.errors, :source_plan_id),
          do: {:already_published, publication_id(plan_id)},
          else: {:invalid, changeset}
    end
  end

  # A repeated request id answers with the first outcome.
  defp replay(user_id, "publish", %{"publication_id" => id}) do
    case Repo.one(
           from(p in Publication, where: p.id == ^id and p.user_id == ^user_id),
           @repo_opts
         ) do
      nil -> Repo.rollback(:gone)
      publication -> %{publication: publication, duplicate: true}
    end
  end

  defp replay(_user_id, _action, _result), do: Repo.rollback(:gone)

  # -- shared reads ------------------------------------------------------------------------

  defp owned_plan(%Scope{user: user}, plan_id) do
    with {:ok, id} <- Ecto.UUID.cast(plan_id) do
      Repo.one(from(p in Plan, where: p.id == ^id and p.user_id == ^user.id), @repo_opts)
    else
      _ -> nil
    end
  end

  defp publication_id(plan_id) do
    Repo.one(
      from(p in Publication, where: p.source_plan_id == ^plan_id, select: p.id),
      @repo_opts
    )
  end

  defp not_published(%Plan{id: id}) do
    case publication_id(id) do
      nil -> :ok
      publication_id -> {:error, {:already_published, publication_id}}
    end
  end

  defp refuse_published(plan) do
    with {:error, {:already_published, id}} <- not_published(plan), do: {:already_published, id}
  end

  defp validate_form(%Plan{name: name}, params) do
    case PublishForm.apply(PublishForm.changeset(%PublishForm{title: name}, params)) do
      {:ok, form} -> {:ok, form}
      {:error, changeset} -> {:invalid, changeset}
    end
  end

  defp build_document(scope, %Plan{id: plan_id}, lock?) do
    {blocks, exercises} = load_rows(scope, plan_id, lock?)
    Snapshot.build(blocks, exercises)
  end

  # The plan's blocks and the exercises they use, with their material, in the author's content
  # language. With `lock?` the exercises are held `FOR SHARE` until the transaction ends.
  defp load_rows(scope, plan_id, lock?) do
    blocks = Repo.all(from(b in Block, where: b.plan_id == ^plan_id), @repo_opts)
    ids = blocks |> Enum.map(& &1.exercise_id) |> Enum.uniq()
    query = from(e in Exercise, where: e.id in ^ids, preload: [:clips, :audio_items])
    query = if lock?, do: lock(query, "FOR SHARE"), else: query

    exercises =
      query
      |> Repo.all(@repo_opts)
      |> Templates.localize(Languages.content(scope.user.locale))

    {blocks, exercises}
  end

  defp preview_map(scope, form, document) do
    %{
      form: form,
      author_name: Accounts.display_name(scope.user),
      detail: Snapshot.detail(document),
      digest: document |> Snapshot.digest(form) |> Base.encode64()
    }
  end
end
