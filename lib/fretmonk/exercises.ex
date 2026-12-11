defmodule Fretmonk.Exercises do
  @moduledoc """
  A user's personal exercise library (contracts/exercises-context.md).

  Every function takes a `%Scope{}` first and touches only that user's rows. Ids that are
  missing, malformed or owned by someone else are indistinguishable: `nil` or
  `{:error, :not_found}`. Nothing here logs exercise content.
  """
  import Ecto.Query

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Exercises.{AudioItem, Category, Exercise, FaultInjection, NameKey, VideoClip}
  alias Fretmonk.Practice
  alias Fretmonk.Repo

  # Bound parameters hold names, instructions and search text, so queries are never logged.
  @repo_opts [log: false]

  @type warnings :: [:duplicate_name]

  @doc "Initial values of a new exercise (R-15)."
  def new_exercise_defaults do
    %{
      name: "",
      category: :technique,
      default_duration_minutes: 15,
      default_start_bpm: 60,
      default_target_bpm: 120,
      instructions: ""
    }
  end

  @doc """
  The user's exercises ordered by `name_key, inserted_at, id`.

  Options: `:q` (accent- and case-insensitive name search; blank means all) and
  `:category` (`nil` means all).
  """
  def list_exercises(%Scope{} = scope, opts \\ []) do
    scope
    |> owned()
    |> filter_by_name(Keyword.get(opts, :q))
    |> filter_by_category(Keyword.get(opts, :category))
    |> order_by([e], asc: e.name_key, asc: e.inserted_at, asc: e.id)
    |> select_merge([e], %{
      clip_count: subquery(clip_count_query()),
      audio_count: subquery(audio_count_query()),
      has_tablature: fragment("jsonb_array_length(?) > 0", e.tab_notes),
      has_fretboard: not is_nil(e.fretboard)
    })
    |> Repo.all(@repo_opts)
  end

  # Correlated count so the list never loads the clips themselves (R-12).
  defp clip_count_query do
    from(c in VideoClip, where: c.exercise_id == parent_as(:exercise).id, select: count())
  end

  defp audio_count_query do
    from(a in AudioItem, where: a.exercise_id == parent_as(:exercise).id, select: count())
  end

  @doc """
  The user's exercises together with the visible team templates, in the order of
  `list_exercises/2` and with the same `:q` and `:category` options (one query).
  """
  def list_library(%Scope{} = scope, opts \\ []) do
    scope
    |> library()
    |> filter_by_name(Keyword.get(opts, :q))
    |> filter_by_category(Keyword.get(opts, :category))
    |> order_by([e], asc: e.name_key, asc: e.inserted_at, asc: e.id)
    |> select_merge([e], %{
      clip_count: subquery(clip_count_query()),
      audio_count: subquery(audio_count_query()),
      has_tablature: fragment("jsonb_array_length(?) > 0", e.tab_notes),
      has_fretboard: not is_nil(e.fretboard)
    })
    |> Repo.all(@repo_opts)
  end

  @doc """
  The unfiltered sizes of the library: `%{own: n, templates: m}`. "N of M" uses
  `M = own + templates`.
  """
  def library_counts(%Scope{user: user}) do
    from(e in Exercise,
      where: e.user_id == ^user.id or (is_nil(e.user_id) and e.listed),
      select: %{
        own: count(fragment("?", e.user_id)),
        templates: count(e.id) - count(fragment("?", e.user_id))
      }
    )
    |> Repo.one(@repo_opts)
  end

  @doc """
  Resolves a library address: `{:own, exercise_with_clips}`, `{:template, exercise}` or `nil`
  when the id is missing, malformed, hidden or someone else's.
  """
  def get_library_item(%Scope{} = scope, id) do
    case get_exercise(scope, id) do
      %Exercise{} = exercise ->
        {:own, exercise}

      nil ->
        case get_visible_template(scope, id) do
          %Exercise{} = template -> {:template, template}
          nil -> nil
        end
    end
  end

  @doc "A visible team template, or `nil` when missing, malformed, hidden or not a template."
  def get_visible_template(%Scope{}, id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} ->
        from(e in Exercise, where: e.id == ^uuid and is_nil(e.user_id) and e.listed)
        |> Repo.one(@repo_opts)

      :error ->
        nil
    end
  end

  @doc "The ids in `ids` the user can use: their own exercises and visible templates."
  def usable_exercise_ids(%Scope{} = scope, ids) when is_list(ids) do
    scope
    |> library()
    |> where([e], e.id in ^ids)
    |> select([e], e.id)
    |> Repo.all(@repo_opts)
    |> MapSet.new()
  end

  @doc "The total number of the user's exercises."
  def count_exercises(%Scope{} = scope),
    do: scope |> owned() |> Repo.aggregate(:count, :id, @repo_opts)

  @doc "The user's exercise, or `nil` when missing, foreign or `id` is not a UUID."
  def get_exercise(%Scope{} = scope, id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} ->
        scope
        |> owned()
        |> where([e], e.id == ^uuid)
        |> preload([:clips, :audio_items])
        |> Repo.one(@repo_opts)

      :error ->
        nil
    end
  end

  @doc "A changeset for forms."
  def change_exercise(%Exercise{} = exercise, attrs \\ %{}),
    do: Exercise.changeset(exercise, attrs)

  @doc "Creates an exercise owned by the scope's user."
  def create_exercise(%Scope{user: user} = scope, attrs) do
    FaultInjection.maybe_fail!(:exercise_save, user.id)

    %Exercise{user_id: user.id}
    |> Exercise.changeset(attrs)
    |> Repo.insert(@repo_opts)
    |> case do
      {:ok, exercise} ->
        exercise = Repo.preload(exercise, [:clips, :audio_items], @repo_opts)
        {:ok, exercise, warnings(scope, exercise)}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  @doc """
  Updates an exercise if it is still at `expected_version` (optimistic lock, R-05).

  Invalid attributes are reported before the version is checked.
  """
  def update_exercise(%Scope{user: user} = scope, id, expected_version, attrs) do
    FaultInjection.maybe_fail!(:exercise_save, user.id)

    case get_exercise(scope, id) do
      nil ->
        if get_visible_template(scope, id), do: {:error, :template}, else: {:error, :not_found}

      exercise ->
        %{exercise | lock_version: expected_version}
        |> Exercise.changeset(attrs)
        |> Ecto.Changeset.optimistic_lock(:lock_version)
        |> Repo.update([stale_error_field: :lock_version] ++ @repo_opts)
        |> case do
          {:ok, updated} -> {:ok, updated, warnings(scope, updated)}
          {:error, changeset} -> update_failure(scope, id, changeset)
        end
    end
  end

  defp update_failure(scope, id, changeset) do
    if Keyword.has_key?(changeset.errors, :lock_version) do
      case get_exercise(scope, id) do
        nil -> {:error, :not_found}
        latest -> {:error, :stale, latest}
      end
    else
      {:error, changeset}
    end
  end

  @doc """
  Deletes an exercise for good. Its tempo entries keep the exercise's current name and are
  unlinked in the same transaction (FR-021).
  """
  def delete_exercise(%Scope{} = scope, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         {:ok, :ok} <- Repo.transaction(fn -> delete_owned(scope, uuid) end, @repo_opts) do
      :ok
    else
      {:error, :template} -> {:error, :template}
      _ -> {:error, :not_found}
    end
  end

  defp delete_owned(scope, uuid) do
    exercise =
      scope |> owned() |> where([e], e.id == ^uuid) |> lock("FOR UPDATE") |> Repo.one(@repo_opts)

    case exercise do
      nil ->
        if get_visible_template(scope, uuid),
          do: Repo.rollback(:template),
          else: Repo.rollback(:not_found)

      %Exercise{} ->
        :ok = Practice.detach_exercise_entries(scope, uuid)
        {1, _} = scope |> owned() |> where([e], e.id == ^uuid) |> Repo.delete_all(@repo_opts)
        :ok
    end
  end

  @doc "The ids in `ids` that belong to the scope's user (one query)."
  def owned_exercise_ids(%Scope{} = scope, ids) when is_list(ids) do
    scope
    |> owned()
    |> where([e], e.id in ^ids)
    |> select([e], e.id)
    |> Repo.all(@repo_opts)
    |> MapSet.new()
  end

  @doc """
  The smallest `Clip n` name (`n ≥ 1`, rendered by `namer`) not already in `names`.
  """
  def next_default_clip_name(names, namer) when is_list(names) and is_function(namer, 1) do
    1
    |> Stream.iterate(&(&1 + 1))
    |> Stream.map(namer)
    |> Enum.find(&(&1 not in names))
  end

  @doc "Whether another exercise of the user (not `except_id`) has the same normalised name."
  def duplicate_name?(%Scope{} = scope, name, except_id) do
    key = NameKey.normalize(name)

    scope
    |> owned()
    |> where([e], e.name_key == ^key)
    |> exclude_id(except_id)
    |> Repo.exists?(@repo_opts)
  end

  defp warnings(scope, exercise),
    do: if(duplicate_name?(scope, exercise.name, exercise.id), do: [:duplicate_name], else: [])

  defp owned(%Scope{user: user}),
    do: from(e in Exercise, as: :exercise, where: e.user_id == ^user.id)

  defp library(%Scope{user: user}) do
    from(e in Exercise,
      as: :exercise,
      where: e.user_id == ^user.id or (is_nil(e.user_id) and e.listed)
    )
  end

  defp exclude_id(query, nil), do: query
  defp exclude_id(query, id), do: where(query, [e], e.id != ^id)

  defp filter_by_name(query, q) when is_binary(q) do
    case NameKey.normalize(q) do
      "" -> query
      key -> where(query, [e], like(e.name_key, ^"%#{escape_like(key)}%"))
    end
  end

  defp filter_by_name(query, _), do: query

  defp filter_by_category(query, category) do
    case Category.parse(category) do
      nil -> query
      parsed -> where(query, [e], e.category == ^parsed)
    end
  end

  defp escape_like(term), do: String.replace(term, ["\\", "%", "_"], &("\\" <> &1))
end
