defmodule Fretmonk.Exercises do
  @moduledoc """
  A user's personal exercise library (contracts/exercises-context.md).

  Every function takes a `%Scope{}` first and touches only that user's rows. Ids that are
  missing, malformed or owned by someone else are indistinguishable: `nil` or
  `{:error, :not_found}`. Nothing here logs exercise content.
  """
  import Ecto.Query

  alias Fretmonk.Accounts.Scope

  alias Fretmonk.Exercises.{
    AudioItem,
    Category,
    Exercise,
    ChordLabelMode,
    FaultInjection,
    Fretboard,
    NameKey,
    Tablature,
    VideoClip
  }

  alias Fretmonk.{Entitlements, Languages, Practice, Repo, Templates}
  alias Fretmonk.Templates.TemplateText

  require Tablature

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
    |> filter_by_own_name(Keyword.get(opts, :q))
    |> filter_by_category(Keyword.get(opts, :category))
    |> order_by([e], asc: e.name_key, asc: e.inserted_at, asc: e.id)
    |> select_merge([e], %{
      clip_count: subquery(clip_count_query()),
      audio_count: subquery(audio_count_query()),
      has_tablature: Tablature.has_tablature(e.tablatures),
      has_fretboard: not is_nil(e.fretboard),
      chord_count: fragment("jsonb_array_length(?)", e.chords)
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

  `:origin` keeps only own exercises (`:mine`) or only templates (`:templates`); `:all` or `nil`
  keeps both. `:ids` limits the rows to those ids. Every template row carries `has_own_version`:
  whether the user has an exercise copied from it.
  """
  def list_library(%Scope{user: user} = scope, opts \\ []) do
    scope
    |> library()
    |> filter_by_name(Keyword.get(opts, :q))
    |> filter_by_category(Keyword.get(opts, :category))
    |> filter_by_origin(Keyword.get(opts, :origin))
    |> filter_by_ids(Keyword.get(opts, :ids))
    |> order_by([e, t],
      asc: coalesce(t.name_key, e.name_key),
      asc: e.inserted_at,
      asc: e.id
    )
    |> select_merge([e], %{
      clip_count: subquery(clip_count_query()),
      audio_count: subquery(audio_count_query()),
      has_tablature: Tablature.has_tablature(e.tablatures),
      has_fretboard: not is_nil(e.fretboard),
      chord_count: fragment("jsonb_array_length(?)", e.chords),
      has_own_version:
        is_nil(e.user_id) and
          exists(
            from(c in Exercise,
              where: c.template_id == parent_as(:exercise).id and c.user_id == ^user.id,
              select: 1
            )
          )
    })
    |> Repo.all(@repo_opts)
    |> Templates.localize(content_language(scope))
  end

  defp content_language(%Scope{user: user}), do: Languages.content(user.locale)

  @doc """
  The sizes of the library: `%{own: n, templates: m}`. With `:q` and `:category` (as in
  `list_library/2`) they count only the matching rows; without them, the whole library.
  """
  def library_counts(%Scope{} = scope, opts \\ []) do
    scope
    |> library()
    |> filter_by_name(Keyword.get(opts, :q))
    |> filter_by_category(Keyword.get(opts, :category))
    |> select([e], %{
      own: count(fragment("?", e.user_id)),
      templates: count(e.id) - count(fragment("?", e.user_id))
    })
    |> Repo.one(@repo_opts)
  end

  @doc """
  Resolves a library address: `{:own, exercise_with_clips}`, `{:template, exercise_with_material}` or `nil`
  when the id is missing, malformed, hidden or someone else's.
  """
  def get_library_item(%Scope{} = scope, id) do
    case get_exercise(scope, id) do
      %Exercise{} = exercise ->
        {:own, exercise}

      nil ->
        case get_visible_template_with_material(scope, id) do
          %Exercise{} = template -> {:template, template}
          nil -> nil
        end
    end
  end

  @doc """
  The tablatures and diagram payloads of a template for the read-only views (`nil` when the
  template has no notes or a Blank diagram).
  """
  @spec material_payloads(map()) :: %{
          tablatures: [map()] | nil,
          chords: [map()],
          chord_label_mode: String.t(),
          fretboard: map() | nil
        }
  def material_payloads(template) when is_map(template) do
    %{
      tablatures: tablatures_payload(template),
      chords: Map.get(template, :chords) || [],
      chord_label_mode: ChordLabelMode.read(Map.get(template, :chord_label_mode)),
      fretboard: Fretboard.to_payload(template.fretboard, template.tuning)
    }
  end

  # `nil` when no tablature has a note; otherwise the whole list, blank variations included.
  defp tablatures_payload(%{tablatures: tablatures} = template) do
    if Tablature.has_notes?(tablatures), do: Tablature.to_payload(template).tablatures
  end

  @doc "A visible team template, or `nil` when missing, malformed, hidden or not a template."
  def get_visible_template(%Scope{} = scope, id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} ->
        from(e in Exercise, where: e.id == ^uuid and is_nil(e.user_id) and e.listed)
        |> Repo.one(@repo_opts)
        |> case do
          %Exercise{} = template -> Templates.localize(template, content_language(scope))
          nil -> nil
        end

      :error ->
        nil
    end
  end

  @doc "A visible team template with its `clips` and `audio_items` preloaded, or `nil`."
  def get_visible_template_with_material(%Scope{} = scope, id) do
    case get_visible_template(scope, id) do
      %Exercise{} = template -> Repo.preload(template, [:clips, :audio_items], @repo_opts)
      nil -> nil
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

  @doc "A changeset for forms, bounded by the scope's entitlements."
  def change_exercise(%Scope{} = scope, %Exercise{} = exercise, attrs \\ %{}),
    do: Exercise.changeset(exercise, attrs, Entitlements.for_scope(scope))

  @doc """
  Creates an exercise owned by the scope's user.

  `template_id:` records the team template the exercise was customized from (#64); an id that
  is not a visible template is ignored, so the exercise counts as created by the user.
  """
  def create_exercise(%Scope{user: user} = scope, attrs, opts \\ []) do
    FaultInjection.maybe_fail!(:exercise_save, user.id)

    %Exercise{user_id: user.id, template_id: source_template_id(scope, opts[:template_id])}
    |> Exercise.changeset(attrs, Entitlements.for_user_id(user.id))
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
        |> Exercise.changeset(attrs, Entitlements.for_user_id(user.id))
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

  @doc "Whether another exercise of the user (not `except_id`) has the same normalised name."
  def duplicate_name?(%Scope{} = scope, name, except_id) do
    key = NameKey.normalize(name)

    scope
    |> owned()
    |> where([e], e.name_key == ^key)
    |> exclude_id(except_id)
    |> Repo.exists?(@repo_opts)
  end

  defp source_template_id(_scope, nil), do: nil

  defp source_template_id(scope, id) do
    case get_visible_template(scope, id) do
      %Exercise{id: template_id} -> template_id
      nil -> nil
    end
  end

  defp warnings(scope, exercise),
    do: if(duplicate_name?(scope, exercise.name, exercise.id), do: [:duplicate_name], else: [])

  defp owned(%Scope{user: user}),
    do: from(e in Exercise, as: :exercise, where: e.user_id == ^user.id)

  # Template rows join the text of the user's language, so name search and order use the name
  # the user sees (`coalesce(t.name_key, e.name_key)`, R-09).
  defp library(%Scope{user: user} = scope) do
    language = content_language(scope)

    from(e in Exercise,
      as: :exercise,
      left_join: t in TemplateText,
      on: t.exercise_id == e.id and t.language == ^language,
      where: e.user_id == ^user.id or (is_nil(e.user_id) and e.listed)
    )
  end

  defp exclude_id(query, nil), do: query
  defp exclude_id(query, id), do: where(query, [e], e.id != ^id)

  defp filter_by_name(query, q) when is_binary(q) do
    case NameKey.normalize(q) do
      "" ->
        query

      key ->
        where(query, [e, t], like(coalesce(t.name_key, e.name_key), ^"%#{escape_like(key)}%"))
    end
  end

  defp filter_by_name(query, _), do: query

  defp filter_by_own_name(query, q) when is_binary(q) do
    case NameKey.normalize(q) do
      "" -> query
      key -> where(query, [e], like(e.name_key, ^"%#{escape_like(key)}%"))
    end
  end

  defp filter_by_own_name(query, _), do: query

  defp filter_by_category(query, category) do
    case Category.parse(category) do
      nil -> query
      parsed -> where(query, [e], e.category == ^parsed)
    end
  end

  defp filter_by_origin(query, :mine), do: where(query, [e], not is_nil(e.user_id))
  defp filter_by_origin(query, :templates), do: where(query, [e], is_nil(e.user_id))
  defp filter_by_origin(query, _all), do: query

  defp filter_by_ids(query, nil), do: query
  defp filter_by_ids(query, ids) when is_list(ids), do: where(query, [e], e.id in ^ids)

  defp escape_like(term), do: String.replace(term, ["\\", "%", "_"], &("\\" <> &1))
end
