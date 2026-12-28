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
  alias Fretmonk.{Entitlements, Languages, Repo, Templates}
  alias Fretmonk.Plans.{Block, Change, Ledger, Plan}
  alias Fretmonk.Publications.{Publication, PublishForm, Snapshot}

  @repo_opts [log: false]

  @doc """
  What the Plan screen needs to choose between "Publish to gallery", the disabled action and
  the publication marks. `changed?` is computed only while the publication is `:published` or `:withdrawn_by_team`
  (research R-04): the document publishing would build now differs from the stored one.
  """
  @spec publish_state(Scope.t(), term()) ::
          {:ok,
           %{
             block_count: non_neg_integer(),
             publication_id: Ecto.UUID.t() | nil,
             status: nil | :published | :withdrawn_by_author | :withdrawn_by_team,
             reach: nil | :signed_in | :public,
             changed?: boolean()
           }}
          | :not_found
  def publish_state(%Scope{} = scope, plan_id) do
    case owned_plan(scope, plan_id) do
      nil ->
        :not_found

      %Plan{id: id} ->
        count =
          Repo.aggregate(from(b in Block, where: b.plan_id == ^id), :count, :id, @repo_opts)

        publication =
          Repo.one(
            from(p in Publication,
              where: p.source_plan_id == ^id,
              select: %{
                id: p.id,
                status: p.status,
                reach: p.reach,
                content: p.content,
                plan_id: p.source_plan_id
              }
            ),
            @repo_opts
          )

        {:ok,
         %{
           block_count: count,
           publication_id: publication && publication.id,
           status: publication && publication.status,
           reach: publication && publication.reach,
           changed?: publication != nil and changed_plans(scope, [publication]) != []
         }}
    end
  end

  @doc """
  The publication mark of every plan of the user that has one, in any state:
  `%{plan_id => %{status, changed?}}`, in a fixed number of queries (research R-05).
  """
  @spec marks(Scope.t()) :: %{Ecto.UUID.t() => %{status: atom(), changed?: boolean()}}
  def marks(%Scope{user: user} = scope) do
    publications =
      Repo.all(
        from(p in Publication,
          where: p.user_id == ^user.id and not is_nil(p.source_plan_id),
          select: %{id: p.id, status: p.status, content: p.content, plan_id: p.source_plan_id}
        ),
        @repo_opts
      )

    changed = MapSet.new(changed_plans(scope, publications))

    Map.new(publications, fn p ->
      {p.plan_id, %{status: p.status, changed?: MapSet.member?(changed, p.plan_id)}}
    end)
  end

  @doc """
  The form changeset for `plan_id`. It is prefilled with the plan's publication (any state)
  when it has one, else the title with the plan name. Validation only; nothing is written.
  """
  @spec change_form(Scope.t(), term(), map()) :: {:ok, Changeset.t()} | :not_found
  def change_form(%Scope{} = scope, plan_id, params \\ %{}) do
    case owned_plan(scope, plan_id) do
      nil -> :not_found
      %Plan{} = plan -> {:ok, PublishForm.changeset(prefill(plan), params)}
    end
  end

  @doc """
  Validates the form and builds exactly what would be published, writing nothing.

  `{:ok, %{form, author_name, detail, digest}}` (the digest is base64), `{:invalid, changeset}`
  or `{:error, reason}` with `reason` one of `:not_found`, `:no_blocks`, `:withdrawn_by_team`,
  `{:invalid_media, exercise_name}` or `{:already_published, publication_id}`.
  """
  @spec preview(Scope.t(), term(), map()) ::
          {:ok, map()} | {:invalid, Changeset.t()} | {:error, term()}
  def preview(%Scope{} = scope, plan_id, form_params) do
    with %Plan{} = plan <- owned_plan(scope, plan_id) || {:error, :not_found},
         {:ok, withdrawn} <- publish_target(plan),
         {:ok, form} <- validate_form(plan, form_params),
         built = build_document(scope, plan, false),
         :ok <- team_block_lifted(withdrawn, built),
         {:ok, document} <- built do
      {:ok, preview_map(scope, form, document)}
    end
  end

  @doc """
  Like `preview/3` for a plan whose publication is `:published`: the exact document an update
  would store. Writes nothing. Other states are `{:error, {:not_published, status}}`.
  """
  @spec preview_update(Scope.t(), term(), map()) ::
          {:ok, map()} | {:invalid, Changeset.t()} | {:error, term()}
  def preview_update(%Scope{} = scope, plan_id, form_params) do
    with %Plan{} = plan <- owned_plan(scope, plan_id) || {:error, :not_found},
         {:ok, publication} <- published_row(plan),
         {:ok, form} <- validate_form(plan, form_params),
         {:ok, document} <- build_document(scope, plan, false) do
      {:ok,
       scope
       |> preview_map(form, document)
       |> Map.put(:makes_public?, publication.reach == :signed_in)}
    end
  end

  @doc """
  Publishes `plan_id` at most once per `request_id` (research R-06): one transaction that
  locks the user, records the request id, locks the plan, builds the snapshot and compares its
  digest with the one the owner previewed.

  Returns `{:ok, %{publication: p, duplicate: boolean}}`, `{:invalid, changeset}`,
  `{:error, :no_blocks | {:invalid_media, name}}`, `{:error, :withdrawn_by_team}`,
  `{:changed, preview}`, `{:already_published, publication_id}`, `:not_found`, `:gone` or
  `:failed`. A publication withdrawn by its author is published again on the same row.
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

  @doc """
  Replaces the card values and the snapshot of the plan's `:published` publication with what
  the owner previewed, at most once per `request_id`. `published_at` is kept, and the update
  is never rate limited (FR-009).

  Returns `{:ok, %{publication: p, unchanged?: boolean, duplicate: boolean}}`,
  `{:invalid, changeset}`, `{:error, :no_blocks | {:invalid_media, name}}`,
  `{:changed, preview}`, `{:not_published, status}`, `:not_found`, `:gone` or `:failed`.
  An update of a signed-in-only publication also makes it public (FR-015a).
  """
  @spec update_publication(Scope.t(), term(), term(), %{form: map(), digest: term()}) :: term()
  def update_publication(%Scope{user: user} = scope, request_id, plan_id, %{
        form: params,
        digest: digest
      }) do
    Ledger.run(
      user.id,
      request_id,
      "update_publication",
      fn -> update_locked(scope, plan_id, params, digest) end,
      &replay/3
    )
  rescue
    _error -> :failed
  end

  @doc """
  Makes the plan's `:published`, signed-in-only publication public at most once per
  `request_id` (FR-015, FR-016). Reach is never narrowed again except by withdrawing.

  Returns `{:ok, %{publication_id: id, already_public?: boolean, duplicate: boolean}}`,
  `:not_found` (foreign or missing plan, no publication, withdrawn by the author or the team),
  `:gone` or `:failed`.
  """
  @spec make_public(Scope.t(), term(), term()) :: term()
  def make_public(%Scope{user: user}, request_id, plan_id) do
    Ledger.run(
      user.id,
      request_id,
      "make_publication_public",
      fn -> make_public_locked(user.id, plan_id) end,
      &replay/3
    )
  rescue
    _error -> :failed
  end

  @doc """
  Withdraws the plan's `:published` publication from the gallery at most once per `request_id`.
  Its content is kept so the author can publish again later.

  Returns `{:ok, %{publication_id: id, already_withdrawn?: boolean, duplicate: boolean}}`,
  `:not_found` (foreign or missing plan, no publication, or withdrawn by the team), `:gone` or
  `:failed`.
  """
  @spec withdraw(Scope.t(), term(), term()) :: term()
  def withdraw(%Scope{user: user}, request_id, plan_id) do
    Ledger.run(
      user.id,
      request_id,
      "withdraw_publication",
      fn -> withdraw_locked(user.id, plan_id) end,
      &replay/3
    )
  rescue
    _error -> :failed
  end

  @doc """
  Withdraws the plan's publication iff it is `:published`; for `Plans.delete_plan/3` only, inside
  its ledger transaction and before the plan row is deleted. Returns 0 or 1.
  """
  @spec withdraw_for_plan_deletion!(Ecto.UUID.t()) :: 0 | 1
  def withdraw_for_plan_deletion!(plan_id) do
    {count, _} =
      Repo.update_all(
        from(p in Publication, where: p.source_plan_id == ^plan_id and p.status == :published),
        [set: [status: :withdrawn_by_author, withdrawn_at: DateTime.utc_now()]],
        @repo_opts
      )

    count
  end

  @doc "Deletes the user's publications; for `Accounts.delete_own_account` and `delete_account`."
  @spec erase_for_user!(Ecto.UUID.t()) :: non_neg_integer()
  def erase_for_user!(user_id) do
    {count, _} =
      Repo.delete_all(from(p in Publication, where: p.user_id == ^user_id), @repo_opts)

    count
  end

  # -- the locked part of `publish/4` ------------------------------------------------------

  defp publish_locked(scope, request_id, plan_id, params, digest) do
    with {:ok, plan} <- lock_plan(scope.user.id, plan_id),
         {:ok, withdrawn} <- lock_publish_target(plan),
         :ok <- check_publish_rate(scope.user.id, request_id),
         {:ok, form} <- validate_form(plan, params),
         {:ok, document} <- build_document(scope, plan, true),
         :ok <- team_block_lifted(withdrawn, {:ok, document}),
         :ok <- same_digest(scope, form, document, digest),
         {:ok, publication} <- insert_or_republish(scope.user.id, plan, withdrawn, form, document) do
      {:ok, %{publication: publication}, %{publication_id: publication.id}}
    end
  end

  # Lock order: plan, publication, status.
  defp withdraw_locked(user_id, plan_id) do
    with {:ok, plan} <- lock_plan(user_id, plan_id),
         %Publication{} = publication <- locked_publication(plan) || :not_found,
         {:ok, publication, already?} <- withdraw_row(publication) do
      {:ok, %{publication_id: publication.id, already_withdrawn?: already?},
       %{publication_id: publication.id, already_withdrawn: already?}}
    end
  end

  defp make_public_locked(user_id, plan_id) do
    with {:ok, plan} <- lock_plan(user_id, plan_id),
         %Publication{status: :published} = publication <- locked_publication(plan) || :not_found,
         {:ok, publication, already?} <- widen(publication) do
      {:ok, %{publication_id: publication.id, already_public?: already?},
       %{publication_id: publication.id, already_public: already?}}
    else
      %Publication{} -> :not_found
      other -> other
    end
  end

  defp widen(%Publication{reach: :public} = publication), do: {:ok, publication, true}

  defp widen(%Publication{} = publication) do
    case Repo.update(
           Publication.make_public_changeset(publication, DateTime.utc_now()),
           @repo_opts
         ) do
      {:ok, updated} -> {:ok, updated, false}
      {:error, _changeset} -> :failed
    end
  end

  defp withdraw_row(%Publication{status: :published} = publication) do
    case Repo.update(Publication.withdraw_changeset(publication, DateTime.utc_now()), @repo_opts) do
      {:ok, updated} -> {:ok, updated, false}
      {:error, _changeset} -> :failed
    end
  end

  defp withdraw_row(%Publication{status: :withdrawn_by_author} = publication),
    do: {:ok, publication, true}

  defp withdraw_row(%Publication{}), do: :not_found

  defp locked_publication(%Plan{id: plan_id}) do
    Repo.one(
      from(p in Publication, where: p.source_plan_id == ^plan_id, lock: "FOR UPDATE"),
      @repo_opts
    )
  end

  # The row `publish` may reuse: none (new publication) or the author's withdrawn one.
  defp lock_publish_target(plan) do
    case locked_publication(plan) do
      nil -> {:ok, nil}
      %Publication{status: :withdrawn_by_author} = publication -> {:ok, publication}
      %Publication{status: :withdrawn_by_team} = publication -> {:ok, publication}
      %Publication{id: id} -> {:already_published, id}
    end
  end

  # A team-withdrawn row may be published again only once the plan's content differs from the
  # withdrawn snapshot (a build error counts as differing). Other rows pass.
  defp team_block_lifted(%Publication{status: :withdrawn_by_team} = publication, built) do
    case built do
      {:ok, document} ->
        if Snapshot.normalize(document) == Snapshot.readable(publication.content),
          do: {:error, :withdrawn_by_team},
          else: :ok

      {:error, _} ->
        :ok
    end
  end

  defp team_block_lifted(_publication, _built), do: :ok

  defp insert_or_republish(user_id, plan, nil, form, document),
    do: insert(user_id, plan, form, document)

  defp insert_or_republish(_user_id, _plan, withdrawn, form, document) do
    changeset =
      Publication.republish_changeset(
        withdrawn,
        publication_attrs(form, document),
        DateTime.utc_now()
      )

    case Repo.update(changeset, @repo_opts) do
      {:ok, publication} -> {:ok, publication}
      {:error, %Changeset{} = changeset} -> {:invalid, changeset}
    end
  end

  # Lock order: plan, publication, status, form, build (exercises FOR SHARE), digest, update.
  defp update_locked(scope, plan_id, params, digest) do
    with {:ok, plan} <- lock_plan(scope.user.id, plan_id),
         {:ok, publication} <- lock_published(plan),
         {:ok, form} <- validate_form(plan, params),
         {:ok, document} <- build_document(scope, plan, true),
         :ok <- same_digest(scope, form, document, digest),
         {:ok, publication, unchanged?} <- replace(publication, form, document) do
      {:ok, %{publication: publication, unchanged?: unchanged?},
       %{publication_id: publication.id, unchanged: unchanged?}}
    end
  end

  defp lock_published(%Plan{id: plan_id}) do
    publication =
      Repo.one(
        from(p in Publication, where: p.source_plan_id == ^plan_id, lock: "FOR UPDATE"),
        @repo_opts
      )

    case publication do
      nil -> :not_found
      %Publication{status: :published} -> {:ok, publication}
      %Publication{status: status} -> {:not_published, status}
    end
  end

  defp replace(publication, form, document) do
    attrs = publication_attrs(form, document)

    cond do
      publication.content_digest != attrs.content_digest ->
        update_content(publication, attrs)

      publication.reach == :signed_in ->
        # Confirming an update always makes the publication public (FR-015a), even when the
        # snapshot is identical.
        changeset = Publication.make_public_changeset(publication, DateTime.utc_now())

        case Repo.update(changeset, @repo_opts) do
          {:ok, updated} -> {:ok, updated, true}
          {:error, %Changeset{} = changeset} -> {:invalid, changeset}
        end

      true ->
        {:ok, publication, true}
    end
  end

  defp update_content(publication, attrs) do
    case Repo.update(Publication.update_changeset(publication, attrs), @repo_opts) do
      {:ok, updated} -> {:ok, updated, false}
      {:error, %Changeset{} = changeset} -> {:invalid, changeset}
    end
  end

  defp publication_attrs(form, document) do
    form
    |> Map.merge(Snapshot.summary(document))
    |> Map.merge(%{content: document, content_digest: Snapshot.digest(document, form)})
  end

  # At most `Entitlements.safety(:publications_per_window)` committed `publish` ledger rows per
  # `Entitlements.safety(:publication_window_s)` (R-06).
  # Refusals roll back, so only successful publications count; the user-row lock serialises this.
  defp check_publish_rate(user_id, request_id) do
    now = Clock.utc_now()
    window_s = Entitlements.safety(:publication_window_s)
    since = DateTime.add(now, -window_s, :second)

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

    if count >= Entitlements.safety(:publications_per_window) do
      free_at =
        oldest |> DateTime.truncate(:second) |> DateTime.add(window_s, :second)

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
    attrs = publication_attrs(form, document)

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

  defp replay(user_id, "update_publication", result) do
    case replay(user_id, "publish", result) do
      %{publication: publication} ->
        %{publication: publication, unchanged?: result["unchanged"] == true, duplicate: true}
    end
  end

  defp replay(user_id, "withdraw_publication", result) do
    case replay(user_id, "publish", result) do
      %{publication: publication} ->
        %{
          publication_id: publication.id,
          already_withdrawn?: result["already_withdrawn"] == true,
          duplicate: true
        }
    end
  end

  defp replay(user_id, "make_publication_public", result) do
    case replay(user_id, "publish", result) do
      %{publication: publication} ->
        %{
          publication_id: publication.id,
          already_public?: result["already_public"] == true,
          duplicate: true
        }
    end
  end

  defp replay(_user_id, _action, _result), do: Repo.rollback(:gone)

  # Ids of the plans whose freshly built document differs from the stored one. Only
  # `:published` and `:withdrawn_by_team` rows are compared; the plans' blocks and exercises
  # load in three queries.
  defp changed_plans(scope, publications) do
    case Enum.filter(publications, &(&1.status in [:published, :withdrawn_by_team])) do
      [] ->
        []

      published ->
        plan_ids = Enum.map(published, & &1.plan_id)
        blocks = Repo.all(from(b in Block, where: b.plan_id in ^plan_ids), @repo_opts)
        by_plan = Enum.group_by(blocks, & &1.plan_id)
        exercises = load_exercises(scope, blocks, false) |> Map.new(&{&1.id, &1})

        for p <- published, changed_document?(by_plan, exercises, p), do: p.plan_id
    end
  end

  defp changed_document?(by_plan, exercises, publication) do
    blocks = Map.get(by_plan, publication.plan_id, [])
    used = blocks |> Enum.map(& &1.exercise_id) |> Enum.uniq()

    case Snapshot.build(blocks, Enum.flat_map(used, &List.wrap(exercises[&1]))) do
      {:ok, document} -> Snapshot.normalize(document) != Snapshot.readable(publication.content)
      {:error, _} -> true
    end
  end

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

  # `{:ok, nil}` for a new publication, `{:ok, row}` for a republish of the author's withdrawn
  # one; refusals as `preview/3` reports them.
  defp publish_target(%Plan{id: id}) do
    case Repo.one(from(p in Publication, where: p.source_plan_id == ^id), @repo_opts) do
      nil -> {:ok, nil}
      %Publication{status: :withdrawn_by_author} = publication -> {:ok, publication}
      %Publication{status: :withdrawn_by_team} = publication -> {:ok, publication}
      %Publication{id: pid} -> {:error, {:already_published, pid}}
    end
  end

  defp published_row(%Plan{id: id}) do
    case Repo.one(from(p in Publication, where: p.source_plan_id == ^id), @repo_opts) do
      nil -> {:error, :not_found}
      %Publication{status: :published} = publication -> {:ok, publication}
      %Publication{status: status} -> {:error, {:not_published, status}}
    end
  end

  defp prefill(%Plan{id: id, name: name}) do
    case Repo.one(from(p in Publication, where: p.source_plan_id == ^id), @repo_opts) do
      nil ->
        %PublishForm{title: name}

      p ->
        %PublishForm{title: p.title, description: p.description, level: p.level, topics: p.topics}
    end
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
    {blocks, load_exercises(scope, blocks, lock?)}
  end

  defp load_exercises(scope, blocks, lock?) do
    ids = blocks |> Enum.map(& &1.exercise_id) |> Enum.uniq()
    query = from(e in Exercise, where: e.id in ^ids, preload: [:clips, :audio_items])
    query = if lock?, do: lock(query, "FOR SHARE"), else: query

    query
    |> Repo.all(@repo_opts)
    |> Templates.localize(Languages.content(scope.user.locale))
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
