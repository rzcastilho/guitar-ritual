defmodule Fretmonk.Gallery do
  @moduledoc """
  The team's ready-made plans (data-model.md § 1–5, research R-04/R-06/R-07).

  This module holds the team-side write path (`apply_items/2`, called by
  `Fretmonk.TeamContent` inside its transaction) and the permanent record of changes.
  There is deliberately no function that lets a user write a gallery plan (FR-011).
  """
  import Ecto.Query

  alias Fretmonk.Accounts.{Scope, User}
  alias Fretmonk.Exercises.{AudioItem, Exercise, NameKey, Tablature, VideoClip}

  alias Fretmonk.Gallery.{
    Level,
    PlanChange,
    PlanInput,
    ReadyBlock,
    ReadyPlan,
    ReadyPlanText,
    Topic
  }

  alias Fretmonk.{Accounts, Languages, Plans}
  alias Fretmonk.Plans.Tool
  alias Fretmonk.Publications.{Publication, Snapshot}
  alias Fretmonk.Repo
  alias Fretmonk.Templates
  alias Fretmonk.Templates.TeamIdentity

  require Tablature

  @repo_opts [log: false]
  @max_changes 500
  @key_format ~r/\A[a-z0-9][a-z0-9-]{0,63}\z/

  @page_size 20
  @max_query_length 200
  @max_terms 10

  @type result :: %{key: String.t(), status: :loaded | :updated | :unchanged}

  @typedoc "The signed-in reader, or `nil` for a visitor with no session (spec 059)."
  @type reader :: Scope.t() | nil

  @type target ::
          {:team_plan, term()}
          | {:team_exercise, term(), term()}
          | {:publication, term()}
          | {:publication_exercise, term(), term()}
  @sources ["team", "community"]

  @type filters :: %{
          q: String.t(),
          level: Level.t() | nil,
          topic: Topic.t() | nil,
          source: String.t() | nil
        }
  @type card :: %{
          id: Ecto.UUID.t(),
          key: String.t() | nil,
          kind: :team | :community,
          author_name: String.t() | nil,
          own?: boolean(),
          title: String.t(),
          description: String.t(),
          level: Level.t(),
          topics: [Topic.t()],
          study_days: non_neg_integer(),
          weekly_minutes: non_neg_integer(),
          published_at: DateTime.t()
        }

  @doc "Number of cards in one page of the list."
  @spec page_size() :: pos_integer()
  def page_size, do: @page_size

  @doc """
  Reads the list filters from address parameters. An unknown level or topic means "All"
  (`nil`); the search text is trimmed and capped, and whitespace-only becomes `""`.
  """
  @spec parse_filters(map()) :: filters()
  def parse_filters(params) when is_map(params) do
    %{
      q: params |> Map.get("q") |> normalize_query(),
      level: params |> Map.get("level") |> cast_with(Level),
      topic: params |> Map.get("topic") |> cast_with(Topic),
      source: params |> Map.get("source") |> cast_source()
    }
  end

  def parse_filters(_params), do: parse_filters(%{})

  @doc "The address parameters of `filters`: only the non-default parts, string keys."
  @spec filters_to_params(filters()) :: %{optional(String.t()) => String.t()}
  def filters_to_params(filters) do
    [
      {"q", filters.q},
      {"level", filters.level},
      {"topic", filters.topic},
      {"source", Map.get(filters, :source)}
    ]
    |> Enum.reject(fn {_name, value} -> value in [nil, ""] end)
    |> Map.new()
  end

  defp normalize_query(q) when is_binary(q),
    do: q |> String.trim() |> String.slice(0, @max_query_length)

  defp normalize_query(_q), do: ""

  defp cast_source(value) when value in @sources, do: value
  defp cast_source(_value), do: nil

  defp cast_with(value, module) do
    case module.cast(value) do
      {:ok, cast} -> cast
      :error -> nil
    end
  end

  @doc """
  Turns typed text into a `to_tsquery` string: normalized (accent- and case-insensitive),
  split on anything that is not a letter or digit, at most #{@max_terms} words, each a prefix
  term (`word:*`) joined with `&`. Only letters and digits survive, so no tsquery operator can
  be injected; blank input gives `""` (no search).
  """
  @spec search_terms(term()) :: String.t()
  def search_terms(q) when is_binary(q) do
    q
    |> NameKey.normalize()
    |> String.split(~r/[^\p{L}\p{N}]+/u, trim: true)
    |> Enum.take(@max_terms)
    |> Enum.map_join(" & ", &(&1 <> ":*"))
  end

  def search_terms(_q), do: ""

  @doc """
  Listed plans and live community publications matching `filters`, newest first
  (`published_at` DESC, `title_key`, `kind`, `id`; an update keeps `published_at`), at most
  #{@page_size} starting at `offset`. The `source` filter keeps one side.
  """
  @spec list_plans(Scope.t(), filters(), non_neg_integer()) :: [card()]
  def list_plans(%Scope{} = scope, filters, offset),
    do: list_plans(scope, filters, offset, language(scope))

  @doc """
  The same list for any `reader` (`nil` is a visitor). `language` is the content language of the
  list; a `%Scope{}` reader ignores it in favour of the account's language, so a signed-in result
  is the one of `list_plans/3`. A visitor sees listed plans and `:public` publications only.
  """
  @spec list_plans(reader(), filters(), non_neg_integer(), String.t()) :: [card()]
  def list_plans(reader, filters, offset, language)
      when (is_nil(reader) or is_struct(reader, Scope)) and is_integer(offset) and offset >= 0 do
    language = reader_language(reader, language)

    from(c in subquery(cards_query(reader, filters, language)),
      order_by: [desc: c.published_at, asc: c.title_key, asc: c.kind, asc: c.id],
      limit: ^@page_size,
      offset: ^offset,
      select: c
    )
    |> Repo.all(@repo_opts)
    |> Enum.map(&to_card/1)
    |> localize(language)
  end

  @doc "How many listed plans and publications match `filters` (no page limit)."
  @spec count_plans(Scope.t(), filters()) :: non_neg_integer()
  def count_plans(%Scope{} = scope, filters), do: count_plans(scope, filters, language(scope))

  @doc "As `count_plans/2`, for any `reader` (`nil` is a visitor); same set as `list_plans/4`."
  @spec count_plans(reader(), filters(), String.t()) :: non_neg_integer()
  def count_plans(reader, filters, language)
      when is_nil(reader) or is_struct(reader, Scope) do
    from(c in subquery(cards_query(reader, filters, reader_language(reader, language))),
      select: count()
    )
    |> Repo.one(@repo_opts)
  end

  defp reader_language(%Scope{} = scope, _language), do: language(scope)
  defp reader_language(nil, language), do: language

  @doc """
  The first `limit` listed team plans, newest first (`published_at` DESC, `title_key`, `id`),
  localized in `language` with the all-or-nothing Portuguese fallback. Cards are `kind: :team`
  with `author_name: nil` and `own?: false`; the landing page shows them (spec 060, R-09).
  """
  @spec landing_plans(String.t(), pos_integer()) :: [card()]
  def landing_plans(language, limit \\ 3) when is_integer(limit) and limit > 0 do
    from(c in subquery(team_cards(%{}, language)),
      order_by: [desc: c.published_at, asc: c.title_key, asc: c.id],
      limit: ^limit,
      select: c
    )
    |> Repo.all(@repo_opts)
    |> Enum.map(&to_card/1)
    |> localize(language)
  end

  defp to_card(row) do
    {kind, row} = Map.pop(row, :kind)
    row = Map.delete(row, :title_key)

    case kind do
      "community" ->
        Map.merge(row, %{
          kind: :community,
          key: nil,
          author_name: Accounts.display_name(%User{name: row.author_name})
        })

      _team ->
        Map.merge(row, %{kind: :team, author_name: nil, own?: false})
    end
  end

  # The team side comes first: a union takes its field types from its first query.
  defp cards_query(reader, filters, language) do
    team = team_cards(filters, language)
    community = community_cards(reader, filters)

    case Map.get(filters, :source) do
      "team" -> team
      "community" -> community
      _all -> union_all(team, ^community)
    end
  end

  defp team_cards(filters, language) do
    filtered(filters, language)
    |> select([p], %{
      id: p.id,
      key: p.team_key,
      title: p.title,
      title_key: p.title_key,
      description: p.description,
      level: p.level,
      topics: p.topics,
      study_days: p.study_days,
      weekly_minutes: p.weekly_minutes,
      published_at: p.published_at,
      kind: fragment("'team'::text"),
      author_name: fragment("NULL::text"),
      own?: fragment("false")
    })
  end

  defp community_cards(reader, filters) do
    from(p in Publication, join: u in User, on: u.id == p.user_id, where: p.status == :published)
    |> readable_by(reader)
    |> filter_community_search(Map.get(filters, :q, ""))
    |> filter_level(Map.get(filters, :level))
    |> filter_topic(Map.get(filters, :topic))
    |> select([p, u], %{
      id: p.id,
      key: fragment("NULL::text"),
      title: p.title,
      title_key: p.title_key,
      description: p.description,
      level: p.level,
      topics: p.topics,
      study_days: p.study_days,
      weekly_minutes: p.weekly_minutes,
      published_at: p.published_at,
      kind: fragment("'community'::text"),
      author_name: u.name
    })
    |> mark_own(reader)
  end

  # A visitor reads `:public` publications only (R(nil), data-model.md § 2).
  defp readable_by(query, nil), do: where(query, [p], p.reach == :public)
  defp readable_by(query, %Scope{}), do: query

  defp mark_own(query, nil), do: select_merge(query, [p], %{own?: fragment("false")})

  defp mark_own(query, %Scope{user: user}),
    do: select_merge(query, [p], %{own?: p.user_id == ^user.id})

  defp filter_community_search(query, q) do
    case search_terms(q) do
      "" ->
        query

      tsquery ->
        where(query, [p], fragment("? @@ to_tsquery('simple', ?)", p.search_document, ^tsquery))
    end
  end

  defp language(%Scope{user: %{locale: locale}}), do: Languages.content(locale)
  defp language(%Scope{}), do: Languages.content(Languages.source().code)

  @doc """
  Shows ready-made plans in the content language `language` (research R-09). `rows` is a map
  or a list of maps with `:id`, `:title` and, optionally, `:description`. A plan with a text row
  in `language` takes **all** its text from it; otherwise it keeps the Portuguese main-row text,
  so title and description never come from different languages. One query for all rows.
  """
  @spec localize(map() | [map()], String.t()) :: map() | [map()]
  def localize(rows, language) when is_list(rows) do
    ids = Enum.map(rows, & &1.id)

    if language == Languages.content(Languages.source().code) or ids == [] do
      rows
    else
      texts =
        from(t in ReadyPlanText, where: t.gallery_plan_id in ^ids and t.language == ^language)
        |> Repo.all(@repo_opts)
        |> Map.new(&{&1.gallery_plan_id, &1})

      Enum.map(rows, fn row ->
        case Map.get(texts, row.id) do
          %ReadyPlanText{} = text ->
            row |> Map.put(:title, text.title) |> put_description(text.description)

          nil ->
            row
        end
      end)
    end
  end

  def localize(row, language) when is_map(row), do: [row] |> localize(language) |> hd()

  defp put_description(row, description),
    do:
      if(Map.has_key?(row, :description), do: Map.put(row, :description, description), else: row)

  @doc """
  Whether at least one listed plan or publication exists for `reader` (`nil` is a visitor, who
  counts `:public` publications only); tells \"no plans yet\" from \"no match\".
  """
  @spec any_plans?(reader()) :: boolean()
  def any_plans?(reader) when is_nil(reader) or is_struct(reader, Scope) do
    from(p in ReadyPlan, where: p.listed) |> Repo.exists?(@repo_opts) or
      from(p in Publication, where: p.status == :published)
      |> readable_by(reader)
      |> Repo.exists?(@repo_opts)
  end

  @doc """
  Whether `reader` (a scope, or `nil` for a visitor) may read `target` (data-model.md § 3),
  with one indexed lookup and no plan data:

  - `:unavailable`: malformed, unknown, unlisted team plan, publication not `:published`, erased
    author, or an exercise that is not part of the plan. Never distinguished (FR-018).
  - `:sign_in_required`: a published `:signed_in` publication and a visitor. This is decided
    before the exercise `ref` is looked at, so a visitor learns nothing about the plan.
  - `:readable`: otherwise.

  The four getters below answer `{:error, :sign_in_required}` / `{:error, :not_found}` exactly
  where this function answers `:sign_in_required` / `:unavailable`, so a plug and the LiveView
  cannot disagree.
  """
  @spec access(reader(), target()) :: :readable | :sign_in_required | :unavailable
  def access(reader, target) when is_nil(reader) or is_struct(reader, Scope) do
    case do_access(reader, target) do
      :readable -> :readable
      :sign_in_required -> :sign_in_required
      _ -> :unavailable
    end
  end

  defp do_access(_reader, {:team_plan, key}) do
    if valid_key?(key) and
         Repo.exists?(from(p in ReadyPlan, where: p.team_key == ^key and p.listed), @repo_opts),
       do: :readable,
       else: :unavailable
  end

  defp do_access(_reader, {:team_exercise, plan_key, template_key}) do
    if valid_key?(plan_key) and valid_key?(template_key) and
         fetch_plan_template(plan_key, template_key) != nil,
       do: :readable,
       else: :unavailable
  end

  defp do_access(reader, {:publication, id}) do
    case readable_publication(reader, id) do
      {:ok, _publication, _name} -> :readable
      other -> other
    end
  end

  defp do_access(reader, {:publication_exercise, id, ref}) do
    with {:ok, publication, _name} <- readable_publication(reader, id),
         true <- Enum.any?(publication.content["exercises"], &(&1["ref"] == ref)) do
      :readable
    else
      :sign_in_required -> :sign_in_required
      _ -> :unavailable
    end
  end

  defp do_access(_reader, _target), do: :unavailable

  # The published publication `id` as `reader` may see it.
  defp readable_publication(reader, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         {%Publication{} = publication, name} <- fetch_publication(uuid) do
      if is_nil(reader) and publication.reach == :signed_in,
        do: :sign_in_required,
        else: {:ok, publication, name}
    else
      _ -> :unavailable
    end
  end

  defp publication_error(:sign_in_required), do: {:error, :sign_in_required}
  defp publication_error(_unavailable), do: {:error, :not_found}

  @doc """
  A live publication by id, in the shape of `get_plan/3` plus `kind: :community`, `key` (the id,
  which the views use to address it), `author_name` (the author's current display name) and
  `own?` (always `false` for a `nil` reader). A malformed, unknown or erased id is
  `{:error, :not_found}`; a `:signed_in` publication and a `nil` reader is
  `{:error, :sign_in_required}` and nothing else.
  """
  @spec get_publication(reader(), term()) ::
          {:ok, map()} | {:error, :not_found | :sign_in_required}
  def get_publication(reader, id) when is_nil(reader) or is_struct(reader, Scope) do
    case readable_publication(reader, id) do
      {:ok, %Publication{} = publication, name} ->
        {:ok,
         publication.content
         |> Snapshot.detail()
         |> Map.merge(%{
           id: publication.id,
           key: publication.id,
           kind: :community,
           title: publication.title,
           description: publication.description,
           level: publication.level,
           topics: publication.topics,
           published_at: publication.published_at,
           author_name: Accounts.display_name(%User{name: name}),
           own?: not is_nil(reader) and publication.user_id == reader.user.id
         })}

      error ->
        publication_error(error)
    end
  end

  @doc """
  One frozen exercise of a publication, read-only, in the shape `exercise_view/1` consumes.
  `{:error, :not_found}` unless the publication is live and has that exercise `ref`;
  `{:error, :sign_in_required}` for a `:signed_in` publication and a `nil` reader.
  """
  @spec get_publication_exercise(reader(), term(), term()) ::
          {:ok, map()} | {:error, :not_found | :sign_in_required}
  def get_publication_exercise(reader, id, ref) when is_nil(reader) or is_struct(reader, Scope) do
    with {:ok, %Publication{} = publication, _name} <- readable_publication(reader, id),
         %{} = exercise <- Enum.find(publication.content["exercises"], &(&1["ref"] == ref)) do
      {:ok,
       %{
         plan: %{id: publication.id, title: publication.title},
         template: Snapshot.template(exercise)
       }}
    else
      :sign_in_required -> {:error, :sign_in_required}
      _ -> {:error, :not_found}
    end
  end

  @doc """
  Reads a publication for copying. Must be called inside a transaction: the row is locked
  `FOR SHARE`. Blocks reference exercises by `template_id` (the document `ref`) and
  `templates` are the exercises in first-use order, each with its clips and audio, so the copy
  code is the one of the team plans. `{:error, :not_found}` for a missing or erased id. Reads
  only (FR-011).
  """
  @spec fetch_publication_for_copy(term()) :: {:ok, map()} | {:error, :not_found}
  def fetch_publication_for_copy(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         {%Publication{} = publication, name} <- fetch_publication_locked(uuid) do
      detail = Snapshot.detail(publication.content)

      blocks =
        Enum.map(detail.blocks, fn block ->
          block |> Map.delete(:template) |> Map.put(:template_id, block_ref(publication, block))
        end)

      {:ok,
       %{
         id: publication.id,
         key: publication.id,
         title: publication.title,
         author_name: Accounts.display_name(%User{name: name}),
         blocks: blocks,
         templates:
           Enum.map(publication.content["exercises"], fn exercise ->
             template = Snapshot.template(exercise)
             Map.put(template, :id, template.key)
           end)
       }}
    else
      _ -> {:error, :not_found}
    end
  end

  defp block_ref(publication, block) do
    publication.content["blocks"]
    |> Enum.find(&(&1["day"] == block.day and &1["position"] == block.position))
    |> Map.fetch!("exercise")
  end

  defp fetch_publication(id) do
    id |> publication_query() |> Repo.one(@repo_opts)
  end

  defp fetch_publication_locked(id) do
    id |> publication_query() |> lock("FOR SHARE OF p0") |> Repo.one(@repo_opts)
  end

  defp publication_query(id) do
    from(p in Publication,
      join: u in User,
      on: u.id == p.user_id,
      where: p.id == ^id and p.status == :published,
      select: {p, u.name}
    )
  end

  @doc """
  Every plan a visitor may read, for the site map (data-model.md `Findable plan`): the listed
  team plans ordered by `team_key`, each with the content languages it has text in (`["pt"]` or
  `["en", "pt"]`), and the ids of the published, public publications ordered by `id`. The same
  predicates as `access(nil, target) == :readable`, so the site map and the page gate cannot
  disagree. Two queries, no cache.
  """
  @spec findable_plans() :: %{
          team: [%{key: String.t(), languages: [String.t()]}],
          community: [String.t()]
        }
  def findable_plans do
    team =
      from(p in ReadyPlan,
        left_join: t in ReadyPlanText,
        on: t.gallery_plan_id == p.id,
        where: p.listed,
        group_by: [p.id, p.team_key],
        order_by: p.team_key,
        select: %{
          key: p.team_key,
          languages:
            fragment(
              "coalesce(array_agg(? ORDER BY ?) FILTER (WHERE ? IS NOT NULL), '{}')",
              t.language,
              t.language,
              t.language
            )
        }
      )
      |> Repo.all(@repo_opts)

    community =
      from(p in Publication,
        join: u in User,
        on: u.id == p.user_id,
        where: p.status == :published and p.reach == :public,
        order_by: p.id,
        select: p.id
      )
      |> Repo.all(@repo_opts)

    %{team: team, community: community}
  end

  @doc """
  A listed plan by team key, with its blocks ordered by `(day, position)` joined to their
  templates (current name and category, R-05), the totals of each day and of the week, and
  `:exercises`: each template once, in first-use order, with its instructions and what material
  it carries (clip and audio counts, tablature, fretboard).
  An unknown or malformed key and an unlisted plan are all `{:error, :not_found}`.

  `language` is the content language to show; `get_plan/2` takes the signed-in reader's own.
  A `nil` reader (a visitor) has none, so the caller passes it to `get_plan/3`.
  """
  @spec get_plan(Scope.t(), term()) :: {:ok, map()} | {:error, :not_found}
  def get_plan(%Scope{} = scope, key), do: get_plan(scope, key, language(scope))

  @doc "`get_plan/2` in the content language `language`, for a scope or a `nil` visitor."
  @spec get_plan(reader(), term(), String.t()) :: {:ok, map()} | {:error, :not_found}
  def get_plan(reader, key, language) when is_nil(reader) or is_struct(reader, Scope) do
    with true <- valid_key?(key),
         %{} = plan <- key |> fetch_listed() |> maybe_localize(language) do
      blocks = plan.id |> plan_blocks() |> localize_blocks(language)

      {:ok,
       plan
       |> Map.put(:blocks, blocks)
       |> Map.put(:languages, plan_languages(plan.id))
       |> Map.put(:exercises, blocks |> plan_exercises() |> Templates.localize(language))
       |> Map.put(:totals, Plans.totals(%{blocks: blocks}))}
    else
      _ -> {:error, :not_found}
    end
  end

  # Sorted content languages with a text row; a listed plan always has the Portuguese one.
  defp plan_languages(plan_id) do
    from(t in ReadyPlanText,
      where: t.gallery_plan_id == ^plan_id,
      order_by: t.language,
      select: t.language
    )
    |> Repo.all(@repo_opts)
  end

  @doc """
  The template of one block of a listed plan, read-only. `{:error, :not_found}` unless the plan
  is listed and one of its blocks references that template.
  """
  @spec get_plan_exercise(Scope.t(), term(), term()) :: {:ok, map()} | {:error, :not_found}
  def get_plan_exercise(%Scope{} = scope, plan_key, template_key),
    do: get_plan_exercise(scope, plan_key, template_key, language(scope))

  @doc "`get_plan_exercise/3` in the content language `language`, for a scope or a `nil` visitor."
  @spec get_plan_exercise(reader(), term(), term(), String.t()) ::
          {:ok, map()} | {:error, :not_found}
  def get_plan_exercise(reader, plan_key, template_key, language)
      when is_nil(reader) or is_struct(reader, Scope) do
    with true <- valid_key?(plan_key) and valid_key?(template_key),
         %{} = found <- fetch_plan_template(plan_key, template_key) do
      plan =
        localize(%{id: found.plan_id, key: found.plan_key, title: found.plan_title}, language)

      {:ok,
       %{
         plan: %{key: plan.key, title: plan.title},
         template: found.template |> Templates.localize(language) |> with_material()
       }}
    else
      _ -> {:error, :not_found}
    end
  end

  @doc """
  Reads a listed plan and its templates for copying, in the content language `language` (contracts/contexts.md § 3). Must be called
  inside a transaction: the plan, its blocks and their templates are locked `FOR SHARE`, so a
  concurrent team update cannot change them mid-copy. Unknown, malformed or unlisted keys are
  `{:error, :not_found}`. This reads only; no user write function lives in this module (FR-011).
  """
  @spec fetch_for_copy(term(), String.t()) :: {:ok, map()} | {:error, :not_found}
  def fetch_for_copy(key, language) do
    with true <- valid_key?(key),
         %{} = plan <- key |> lock_listed() |> maybe_localize(language) do
      blocks = locked_blocks(plan.id)
      template_ids = blocks |> Enum.map(& &1.template_id) |> Enum.uniq()

      {:ok,
       %{
         key: plan.key,
         title: plan.title,
         blocks: blocks,
         templates: template_ids |> locked_templates(blocks) |> Templates.localize(language)
       }}
    else
      _ -> {:error, :not_found}
    end
  end

  defp maybe_localize(nil, _language), do: nil
  defp maybe_localize(row, language), do: localize(row, language)

  defp localize_blocks(blocks, language) do
    templates = blocks |> Enum.map(& &1.template) |> Templates.localize(language)

    blocks
    |> Enum.zip(templates)
    |> Enum.map(fn {block, template} -> %{block | template: template} end)
  end

  defp lock_listed(key) do
    from(p in ReadyPlan,
      where: p.team_key == ^key and p.listed,
      lock: "FOR SHARE",
      select: %{id: p.id, key: p.team_key, title: p.title}
    )
    |> Repo.one(@repo_opts)
  end

  defp locked_blocks(plan_id) do
    from(b in ReadyBlock,
      where: b.gallery_plan_id == ^plan_id,
      order_by: [asc: b.day, asc: b.position],
      lock: "FOR SHARE",
      select: %{
        day: b.day,
        position: b.position,
        duration_minutes: b.duration_minutes,
        start_bpm: b.start_bpm,
        target_bpm: b.target_bpm,
        tools: b.tools,
        template_id: b.exercise_id
      }
    )
    |> Repo.all(@repo_opts)
    |> Enum.map(&%{&1 | tools: Tool.readable(&1.tools)})
  end

  # Templates in first-use order, as the copy assigns names in that order.
  defp locked_templates(template_ids, blocks) do
    by_id =
      from(e in Exercise,
        where: e.id in ^template_ids and is_nil(e.user_id),
        lock: "FOR SHARE",
        select: %{
          id: e.id,
          team_key: e.team_key,
          name: e.name,
          name_key: e.name_key,
          category: e.category,
          default_duration_minutes: e.default_duration_minutes,
          default_start_bpm: e.default_start_bpm,
          default_target_bpm: e.default_target_bpm,
          instructions: e.instructions,
          tuning: e.tuning,
          fretboard: e.fretboard,
          chords: e.chords,
          chord_label_mode: e.chord_label_mode,
          tablatures: e.tablatures
        }
      )
      |> Repo.all(@repo_opts)
      |> Map.new(&{&1.id, &1})

    blocks
    |> Enum.map(& &1.template_id)
    |> Enum.uniq()
    |> Enum.map(&Map.fetch!(by_id, &1))
  end

  defp valid_key?(key), do: is_binary(key) and Regex.match?(@key_format, key)

  defp fetch_listed(key) do
    from(p in ReadyPlan,
      where: p.team_key == ^key and p.listed,
      select: %{
        id: p.id,
        key: p.team_key,
        title: p.title,
        description: p.description,
        level: p.level,
        topics: p.topics,
        study_days: p.study_days,
        weekly_minutes: p.weekly_minutes,
        published_at: p.published_at
      }
    )
    |> Repo.one(@repo_opts)
  end

  defp plan_blocks(plan_id) do
    from(b in ReadyBlock,
      join: e in Exercise,
      on: e.id == b.exercise_id,
      where: b.gallery_plan_id == ^plan_id,
      order_by: [asc: b.day, asc: b.position],
      select: %{
        day: b.day,
        position: b.position,
        duration_minutes: b.duration_minutes,
        start_bpm: b.start_bpm,
        target_bpm: b.target_bpm,
        tools: b.tools,
        template: %{
          id: e.id,
          team_key: e.team_key,
          key: e.team_key,
          name: e.name,
          category: e.category
        }
      }
    )
    |> Repo.all(@repo_opts)
  end

  defp plan_exercises([]), do: []

  defp plan_exercises(blocks) do
    keys = blocks |> Enum.map(& &1.template.key) |> Enum.uniq()

    by_key =
      from(e in Exercise,
        as: :exercise,
        where: is_nil(e.user_id) and e.team_key in ^keys,
        select: %{
          id: e.id,
          team_key: e.team_key,
          key: e.team_key,
          name: e.name,
          category: e.category,
          instructions: e.instructions,
          material: %{
            clips: subquery(clip_count_query()),
            audio: subquery(audio_count_query()),
            tablature?: Tablature.has_tablature(e.tablatures),
            fretboard?: not is_nil(e.fretboard),
            chords: fragment("jsonb_array_length(?)", e.chords)
          }
        }
      )
      |> Repo.all(@repo_opts)
      |> Map.new(&{&1.key, &1})

    keys |> Enum.map(&Map.get(by_key, &1)) |> Enum.reject(&is_nil/1)
  end

  defp clip_count_query do
    from(c in VideoClip, where: c.exercise_id == parent_as(:exercise).id, select: count())
  end

  defp audio_count_query do
    from(a in AudioItem, where: a.exercise_id == parent_as(:exercise).id, select: count())
  end

  # The template's clips and audio, one query each, in position order (no N+1).
  defp with_material(%{id: id} = template) do
    clips = from(c in VideoClip, where: c.exercise_id == ^id, order_by: c.position)
    audio = from(a in AudioItem, where: a.exercise_id == ^id, order_by: a.position)

    template
    |> Map.delete(:id)
    |> Map.merge(%{
      clips: Repo.all(clips, @repo_opts),
      audio_items: Repo.all(audio, @repo_opts)
    })
  end

  defp fetch_plan_template(plan_key, template_key) do
    from(p in ReadyPlan,
      join: b in ReadyBlock,
      on: b.gallery_plan_id == p.id,
      join: e in Exercise,
      as: :exercise,
      on: e.id == b.exercise_id,
      where: p.team_key == ^plan_key and p.listed and e.team_key == ^template_key,
      limit: 1,
      select: %{
        plan_id: p.id,
        plan_key: p.team_key,
        plan_title: p.title,
        template: %{
          id: e.id,
          team_key: e.team_key,
          key: e.team_key,
          name: e.name,
          category: e.category,
          tuning: e.tuning,
          tablatures: e.tablatures,
          fretboard: e.fretboard,
          chords: e.chords,
          chord_label_mode: e.chord_label_mode,
          default_duration_minutes: e.default_duration_minutes,
          default_start_bpm: e.default_start_bpm,
          default_target_bpm: e.default_target_bpm,
          instructions: e.instructions,
          material: %{
            clips: subquery(clip_count_query()),
            audio: subquery(audio_count_query()),
            tablature?: Tablature.has_tablature(e.tablatures),
            fretboard?: not is_nil(e.fretboard),
            chords: fragment("jsonb_array_length(?)", e.chords)
          }
        }
      }
    )
    |> Repo.one(@repo_opts)
  end

  # The search matches the text the user sees: the text row of their language when there is
  # one, otherwise the main row (R-09).
  defp filtered(filters, language) do
    from(p in ReadyPlan,
      as: :plan,
      left_join: t in ReadyPlanText,
      on: t.gallery_plan_id == p.id and t.language == ^language,
      where: p.listed
    )
    |> filter_search(Map.get(filters, :q, ""))
    |> filter_level(Map.get(filters, :level))
    |> filter_topic(Map.get(filters, :topic))
  end

  defp filter_search(query, q) do
    case search_terms(q) do
      "" ->
        query

      tsquery ->
        where(
          query,
          [p, t],
          fragment(
            "coalesce(?, ?) @@ to_tsquery('simple', ?)",
            t.search_document,
            p.search_document,
            ^tsquery
          )
        )
    end
  end

  defp filter_level(query, nil), do: query
  defp filter_level(query, level), do: where(query, [p], p.level == ^level)

  defp filter_topic(query, nil), do: query
  defp filter_topic(query, topic), do: where(query, [p], ^topic in p.topics)

  @doc """
  Loads or updates validated plans inside the caller's transaction.

  Existing rows are locked by key (`FOR UPDATE`, in key order) and the templates the blocks
  reference are locked `FOR SHARE`, so a concurrent template change cannot slip between the
  check and the write. A block whose template is not a listed template rolls the transaction
  back with `{:template_unknown, plan_key, block_index}`; a concurrent first load of the same
  key rolls back with `:conflict`. A change record is written only for `:loaded` and `:updated`.
  """
  @spec apply_items(TeamIdentity.t(), [PlanInput.t()]) :: [result()]
  def apply_items(%TeamIdentity{} = identity, items) do
    existing = lock_existing(items)
    template_ids = lock_templates(items)

    Enum.map(items, fn item ->
      apply_item(identity, item, Map.get(existing, item.key), template_ids)
    end)
  end

  @doc "The change records of one plan key, newest first (at most #{@max_changes})."
  @spec list_changes(term()) :: {:ok, [PlanChange.t()]} | {:error, :key_invalid}
  def list_changes(key) when is_binary(key) do
    if Regex.match?(@key_format, key) do
      {:ok,
       from(c in PlanChange,
         where: c.plan_key == ^key,
         order_by: [desc: c.inserted_at, desc: c.id],
         limit: @max_changes
       )
       |> Repo.all(@repo_opts)}
    else
      {:error, :key_invalid}
    end
  end

  def list_changes(_key), do: {:error, :key_invalid}

  defp lock_existing(items) do
    keys = Enum.map(items, & &1.key)

    ids =
      from(p in ReadyPlan,
        where: p.team_key in ^keys,
        order_by: p.team_key,
        select: p.id,
        lock: "FOR UPDATE"
      )
      |> Repo.all(@repo_opts)

    from(p in ReadyPlan, where: p.id in ^ids)
    |> Repo.all(@repo_opts)
    |> Map.new(&{&1.team_key, &1})
  end

  defp lock_templates(items) do
    keys = items |> Enum.flat_map(& &1.blocks) |> Enum.map(& &1.template) |> Enum.uniq()

    from(e in Exercise,
      where: e.team_key in ^keys and e.listed and is_nil(e.user_id),
      order_by: e.team_key,
      select: {e.team_key, e.id},
      lock: "FOR SHARE"
    )
    |> Repo.all(@repo_opts)
    |> Map.new()
  end

  defp apply_item(identity, item, nil, template_ids) do
    attrs = plan_attrs(item)
    block_rows = block_rows(item, template_ids)
    now = DateTime.utc_now()

    plan =
      %ReadyPlan{}
      |> ReadyPlan.create_changeset(item.key, now, attrs)
      |> Repo.insert(@repo_opts)
      |> case do
        {:ok, plan} -> plan
        {:error, %{errors: [team_key: _]}} -> Repo.rollback(:conflict)
        {:error, changeset} -> Repo.rollback(changeset)
      end

    insert_children(plan, item, block_rows)
    record(identity, "load", item.key)
    %{key: item.key, status: :loaded}
  end

  defp apply_item(identity, item, %ReadyPlan{} = existing, template_ids) do
    attrs = plan_attrs(item)
    block_rows = block_rows(item, template_ids)

    if existing.content_digest == attrs.content_digest do
      %{key: item.key, status: :unchanged}
    else
      plan =
        existing
        |> ReadyPlan.update_changeset(attrs)
        |> Repo.update(@repo_opts)
        |> case do
          {:ok, plan} -> plan
          {:error, changeset} -> Repo.rollback(changeset)
        end

      id = plan.id
      from(t in ReadyPlanText, where: t.gallery_plan_id == ^id) |> Repo.delete_all(@repo_opts)
      from(b in ReadyBlock, where: b.gallery_plan_id == ^id) |> Repo.delete_all(@repo_opts)
      insert_children(plan, item, block_rows)
      record(identity, "update", item.key)
      %{key: item.key, status: :updated}
    end
  end

  # The display copy is the Portuguese text. Without one the plan is unlisted and shows the
  # first stored language, which no user path ever renders (R-02).
  defp plan_attrs(item) do
    source = Languages.content(Languages.source().code)

    {title, description, listed} =
      case item.texts do
        %{^source => text} ->
          {text.title, text.description, true}

        texts ->
          {_lang, text} = texts |> Enum.sort_by(&elem(&1, 0)) |> List.first()
          {text.title, text.description, false}
      end

    %{
      level: item.level,
      topics: item.topics,
      listed: listed,
      title: title,
      title_key: NameKey.normalize(title),
      description: description,
      search_text: NameKey.normalize(title <> " " <> description),
      study_days: item.blocks |> Enum.map(& &1.day) |> Enum.uniq() |> length(),
      weekly_minutes: item.blocks |> Enum.map(& &1.duration_minutes) |> Enum.sum(),
      content_digest: digest(item)
    }
  end

  # SHA-256 of the canonical content. Topic order is already fixed by validation and tools are
  # sorted, so reordering either is not a difference (R-06).
  defp digest(item) do
    canonical = {
      item.level,
      item.topics,
      item.texts |> Enum.sort() |> Enum.map(fn {lang, t} -> {lang, t.title, t.description} end),
      Enum.map(item.blocks, fn b ->
        {b.template, b.day, b.position, b.duration_minutes, b.start_bpm, b.target_bpm,
         Enum.sort(b.tools)}
      end)
    }

    :crypto.hash(:sha256, :erlang.term_to_binary(canonical, [:deterministic]))
  end

  defp block_rows(item, template_ids) do
    now = DateTime.utc_now()

    Enum.map(item.blocks, fn block ->
      exercise_id =
        Map.get(template_ids, block.template) ||
          Repo.rollback({:template_unknown, item.key, block.index})

      %{
        id: Ecto.UUID.generate(),
        exercise_id: exercise_id,
        day: block.day,
        position: block.position,
        duration_minutes: block.duration_minutes,
        start_bpm: block.start_bpm,
        target_bpm: block.target_bpm,
        tools: Enum.sort(block.tools),
        inserted_at: now,
        updated_at: now
      }
    end)
  end

  defp insert_children(%ReadyPlan{id: plan_id}, item, block_rows) do
    now = DateTime.utc_now()

    text_rows =
      for {language, text} <- item.texts do
        %{
          id: Ecto.UUID.generate(),
          gallery_plan_id: plan_id,
          language: language,
          title: text.title,
          description: text.description,
          search_text: NameKey.normalize(text.title <> " " <> text.description),
          inserted_at: now,
          updated_at: now
        }
      end

    Repo.insert_all(ReadyPlanText, text_rows, @repo_opts)

    Repo.insert_all(
      ReadyBlock,
      Enum.map(block_rows, &Map.put(&1, :gallery_plan_id, plan_id)),
      @repo_opts
    )
  end

  defp record(%TeamIdentity{} = identity, action, key) do
    Repo.insert!(
      %PlanChange{
        team_identity_id: identity.id,
        identity_label: identity.label,
        action: action,
        plan_key: key
      },
      @repo_opts
    )
  end
end
