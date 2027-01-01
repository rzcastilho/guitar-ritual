defmodule Fretmonk.Plans do
  @moduledoc """
  A user's weekly plan in blocks (contracts/plans-context.md).

  Every function takes a `%Scope{}` first and touches only that user's rows. Missing,
  malformed and foreign ids are indistinguishable. Nothing here logs names, notes or
  change payloads: every Repo call uses `log: false`.
  """
  use Gettext, backend: FretmonkWeb.Gettext

  import Ecto.Query

  alias Fretmonk.Accounts.Scope

  alias Fretmonk.Exercises.{
    AudioItem,
    AudioLink,
    ChordLabelMode,
    Exercise,
    FaultInjection,
    Fretboard,
    NameKey,
    Tablature,
    VideoClip
  }

  alias Fretmonk.Clock
  alias Fretmonk.{Entitlements, Gallery, Languages, Publications, Templates}
  alias Fretmonk.Metrics
  alias Fretmonk.Plans.{Block, Change, Day, Ledger, Plan, ReadyCopy, Tool}
  alias Fretmonk.Repo

  # Bound parameters hold names and notes, so queries are never logged (R-19).
  @repo_opts [log: false]

  @over_limit_minutes 240
  @copy_rate_max 10
  @copy_rate_window_s 3600
  @max_name_length 100

  @doc "The plan `id` of the scope's user, or `nil` (malformed, missing and foreign ids alike)."
  def get_plan(%Scope{user: user}, id) do
    case Ecto.UUID.cast(id) do
      {:ok, id} ->
        Repo.one(from(p in Plan, where: p.id == ^id and p.user_id == ^user.id), @repo_opts)

      :error ->
        nil
    end
  end

  @doc "The active-plan limit of the scope's tier (FR-003), from the entitlements table."
  def max_active_plans(%Scope{} = scope), do: Entitlements.limit(scope, :active_plans)

  @doc """
  The sort key of every plan list: accent- and case-free name, creation time and id (R-03).
  Takes a map or struct with `name`, `inserted_at` and `id`.
  """
  def plan_order_key(%{name: name, inserted_at: inserted_at, id: id}),
    do: {NameKey.normalize(name), inserted_at, id}

  # The one effective-order key (R-02): the saved position first when the owner has a custom
  # order, name order otherwise. Ties, and plans without a position, fall back to the name key.
  defp plan_sort_key(%{order_position: position} = plan, true),
    do: {position || 0, plan_order_key(plan)}

  defp plan_sort_key(plan, false), do: plan_order_key(plan)

  @doc """
  Whether the user saved an order of their own (FR-006a). Read from the database, not from
  `scope.user`, which may be stale.
  """
  def custom_plan_order?(%Scope{user: user}), do: custom_plan_order?(user.id)

  def custom_plan_order?(user_id) when is_binary(user_id) do
    Repo.one(
      from(u in Fretmonk.Accounts.User, where: u.id == ^user_id, select: u.custom_plan_order),
      @repo_opts
    ) == true
  end

  @doc """
  The user's *effective* active plans in plan order: the saved order when there is one, else by
  name. They are the stored-active plans cut to the active-plan limit of the stored tier (R-05),
  so a Free account that came from Pro with more stored-active plans sees the first ones only;
  the stored `active` of the others is kept until the user changes an activation.
  """
  def list_active_plans(%Scope{user: user}), do: effective_active(user.id)

  # `{effective, hidden}`: the stored-active plans in plan order, split at the tier's limit.
  defp split_active(user_id) do
    custom? = custom_plan_order?(user_id)

    stored =
      from(p in Plan, where: p.user_id == ^user_id and p.active)
      |> Repo.all(@repo_opts)
      |> Enum.sort_by(&plan_sort_key(&1, custom?))

    case Entitlements.limit(Entitlements.for_user_id(user_id), :active_plans) do
      limit when is_integer(limit) -> Enum.split(stored, limit)
      _unlimited -> {stored, []}
    end
  end

  defp effective_active(user_id), do: user_id |> split_active() |> elem(0)

  defp effective_active_ids(user_id),
    do: user_id |> effective_active() |> MapSet.new(& &1.id)

  # Rows read from `plans` carry the effective `active`, never the stored one.
  defp with_effective_active(rows, user_id) do
    ids = effective_active_ids(user_id)
    Enum.map(rows, &%{&1 | active: MapSet.member?(ids, &1.id)})
  end

  @doc "Whether `plan` is one of the scope's effective active plans (R-05)."
  def effectively_active?(%Scope{user: user}, %{id: id}),
    do: MapSet.member?(effective_active_ids(user.id), id)

  @doc """
  The 1-based position of each active plan in plan order, `%{plan_id => rank}`.
  Empty without active plans.
  """
  def plan_ranks(%Scope{} = scope) do
    scope
    |> list_active_plans()
    |> Enum.with_index(1)
    |> Map.new(fn {plan, rank} -> {plan.id, rank} end)
  end

  @doc "How many plans of the user are effectively active, bounded by the active-plan limit."
  def active_count(%Scope{user: user}), do: user.id |> effective_active() |> length()

  @doc "The first active plan in plan order, else the most recently changed one, else `nil`."
  def default_plan(%Scope{user: user} = scope) do
    List.first(list_active_plans(scope)) ||
      Repo.one(
        from(p in Plan,
          where: p.user_id == ^user.id,
          order_by: [desc: p.updated_at, desc: p.inserted_at, asc: p.id],
          limit: 1
        ),
        @repo_opts
      )
  end

  @doc """
  The ids of the plans the user may still edit (R-06): `:all` when the tier has no plan limit or
  the user is at or under it, else the `limit` most recently changed ones (`updated_at`,
  `inserted_at`, `id`, newest first). Derived on every call, never stored (FR-012). Activating,
  deactivating, moving and practicing do not touch `plans.updated_at`, so they never change it.
  """
  @spec editable_plan_ids(Scope.t() | Ecto.UUID.t()) :: :all | MapSet.t()
  def editable_plan_ids(%Scope{user: user}), do: editable_plan_ids(user.id)

  def editable_plan_ids(user_id) when is_binary(user_id) do
    case Entitlements.limit(Entitlements.for_user_id(user_id), :plans) do
      :unlimited ->
        :all

      limit ->
        count =
          Repo.aggregate(from(p in Plan, where: p.user_id == ^user_id), :count, :id, @repo_opts)

        if count <= limit do
          :all
        else
          from(p in Plan,
            where: p.user_id == ^user_id,
            order_by: [desc: p.updated_at, desc: p.inserted_at, desc: p.id],
            limit: ^limit,
            select: p.id
          )
          |> Repo.all(@repo_opts)
          |> MapSet.new()
        end
    end
  end

  @doc "Whether `plan` is outside the editable set (FR-009, FR-010)."
  @spec read_only?(Scope.t() | Ecto.UUID.t(), %{id: Ecto.UUID.t()}) :: boolean()
  def read_only?(owner, %{id: id}), do: read_only_id?(editable_plan_ids(owner), id)

  @doc "Whether `id` is outside the `editable_plan_ids/1` set `editable`."
  @spec read_only_id?(:all | MapSet.t(), Ecto.UUID.t()) :: boolean()
  def read_only_id?(:all, _id), do: false
  def read_only_id?(%MapSet{} = editable, id), do: not MapSet.member?(editable, id)

  # A content write on a read-only plan is refused before it runs (FR-010, R-07).
  defp refuse_read_only(user_id, %{id: _} = plan) do
    if read_only?(user_id, plan) do
      {:read_only, :plan, %{limit: Entitlements.limit(Entitlements.for_user_id(user_id), :plans)}}
    else
      :ok
    end
  end

  @doc "Whether `id` is one of the scope's plans."
  def owns_plan?(%Scope{user: user}, id) do
    case Ecto.UUID.cast(id) do
      {:ok, id} ->
        Repo.exists?(from(p in Plan, where: p.id == ^id and p.user_id == ^user.id), @repo_opts)

      :error ->
        false
    end
  end

  @doc "`:active`, `:no_active` (plans but none active) or `:no_plans`."
  def practice_status(%Scope{user: user}) do
    from(p in Plan,
      where: p.user_id == ^user.id,
      select: {count(p.id), fragment("coalesce(bool_or(?), false)", p.active)}
    )
    |> Repo.one(@repo_opts)
    |> case do
      {0, _} -> :no_plans
      {_, true} -> :active
      {_, false} -> :no_active
    end
  end

  @doc """
  The user's plans: active first in plan order, then the inactive ones by accent- and
  case-free name, creation time and id.
  """
  def list_plans(%Scope{user: user} = scope) do
    from(p in Plan,
      where: p.user_id == ^user.id,
      select: %{
        id: p.id,
        name: p.name,
        active: p.active,
        order_position: p.order_position,
        inserted_at: p.inserted_at,
        updated_at: p.updated_at
      }
    )
    |> Repo.all(@repo_opts)
    |> with_effective_active(user.id)
    |> sort_listed(custom_plan_order?(scope))
  end

  # Active plans in plan order, then inactive plans by name; the sort-only position is dropped.
  defp sort_listed(rows, custom?) do
    rows
    |> Enum.sort_by(&{not &1.active, plan_sort_key(&1, custom? and &1.active)})
    |> Enum.map(&Map.delete(&1, :order_position))
  end

  @doc """
  The rows of the "Meus planos" list, in `list_plans/1` order: each plan with its origin and
  the minutes and study days of its week. A plan without blocks has `week_minutes: 0` and
  `study_days: 0`. One owner-scoped aggregate query.
  """
  def list_plan_rows(%Scope{user: user} = scope) do
    from(p in Plan,
      left_join: b in Block,
      on: b.plan_id == p.id and b.duration_minutes > 0,
      where: p.user_id == ^user.id,
      group_by: p.id,
      select: %{
        id: p.id,
        name: p.name,
        active: p.active,
        origin: p.origin,
        source_author: p.source_author,
        week_minutes: coalesce(sum(b.duration_minutes), 0),
        study_days: count(b.day, :distinct),
        order_position: p.order_position,
        inserted_at: p.inserted_at,
        updated_at: p.updated_at
      }
    )
    |> Repo.all(@repo_opts)
    |> Enum.map(&%{&1 | week_minutes: to_integer(&1.week_minutes)})
    |> with_effective_active(user.id)
    |> sort_listed(custom_plan_order?(scope))
  end

  defp to_integer(%Decimal{} = d), do: Decimal.to_integer(d)
  defp to_integer(n) when is_integer(n), do: n

  @doc "The maximum plan name length in code points (FR-006)."
  def max_name_length, do: @max_name_length

  @doc """
  Plan `plan_id` with its blocks ordered by `day, position`, or `nil` when it is not the
  scope's.

  Exercise name and category are joined at read time, never copied (data-model.md § 2).
  """
  def snapshot(%Scope{} = scope, plan_id) do
    case get_plan(scope, plan_id) do
      nil ->
        nil

      %Plan{} = plan ->
        blocks =
          from(b in Block,
            join: e in Exercise,
            on: e.id == b.exercise_id,
            where: b.plan_id == ^plan.id,
            order_by: [asc: b.day, asc: b.position],
            select: {b, %{id: e.id, team_key: e.team_key, name: e.name}, e.category}
          )
          |> Repo.all(@repo_opts)
          |> localize_names(scope.user.locale)
          |> Enum.map(fn {block, exercise, category} ->
            block_view(block, exercise.name, category, exercise.team_key)
          end)

        %{
          plan_id: plan.id,
          name: plan.name,
          active: effectively_active?(scope, plan),
          origin: origin(plan),
          blocks: blocks
        }
    end
  end

  @doc """
  The blocks of `weekday` for the practice session, one group per active plan that has blocks
  that weekday: `[%{plan_id, plan_name, blocks}]` in plan order, blocks by `position`. Each
  block carries its `plan_id`. Empty without an active plan or blocks. Exercise data is read
  at call time, never copied (FR-013).
  """
  def active_day_blocks(%Scope{user: user} = scope, weekday) do
    ranks = plan_ranks(scope)
    active_ids = Map.keys(ranks)

    from(b in Block,
      join: p in Plan,
      on: p.id == b.plan_id,
      join: e in Exercise,
      on: e.id == b.exercise_id,
      where: p.user_id == ^user.id and p.id in ^active_ids and b.day == ^weekday,
      order_by: [asc: b.position],
      select: %{
        id: b.id,
        plan_id: b.plan_id,
        plan: %{id: p.id, name: p.name, inserted_at: p.inserted_at},
        exercise_id: b.exercise_id,
        position: b.position,
        duration_minutes: b.duration_minutes,
        notes: b.notes,
        tools: b.tools,
        start_bpm: b.start_bpm,
        target_bpm: b.target_bpm,
        exercise_name: e.name,
        category: e.category,
        origin: fragment("CASE WHEN ? IS NULL THEN 'own' ELSE 'template' END", e.team_key),
        instructions: e.instructions,
        tuning: e.tuning,
        tablatures: e.tablatures,
        fretboard: e.fretboard,
        chords: e.chords,
        chord_label_mode: e.chord_label_mode
      }
    )
    |> Repo.all(@repo_opts)
    |> Templates.localize(Languages.content(scope.user.locale),
      id: :exercise_id,
      name: :exercise_name,
      template?: &(&1.origin == "template")
    )
    |> Enum.map(&%{&1 | tools: Tool.readable(&1.tools)})
    |> Enum.map(&with_fretboard/1)
    |> Enum.map(&with_tablatures/1)
    |> with_clips()
    |> with_audio()
    |> Enum.group_by(& &1.plan)
    |> Enum.sort_by(fn {plan, _blocks} -> Map.get(ranks, plan.id, 0) end)
    |> Enum.map(fn {plan, blocks} ->
      %{
        plan_id: plan.id,
        plan_name: plan.name,
        blocks: Enum.map(blocks, &Map.delete(&1, :plan))
      }
    end)
  end

  @doc """
  The blocks of `weekday` that a practice reminder counts, one group per active plan that has
  blocks that weekday: `[%{plan_id, name, blocks: [%{id, duration_minutes}]}]` in plan order.
  Nothing else is read: no exercises, tablatures, clips or audio, so the email cannot carry them
  (spec 063 FR-019, R-08). Takes the account id because it runs without a session.
  """
  def reminder_day_blocks(user_id, weekday) do
    ranks = plan_ranks(%Scope{user: %Fretmonk.Accounts.User{id: user_id}})

    from(b in Block,
      join: p in Plan,
      on: p.id == b.plan_id,
      where: p.user_id == ^user_id and p.id in ^Map.keys(ranks) and b.day == ^weekday,
      order_by: [asc: b.position],
      select: {p.id, p.name, %{id: b.id, duration_minutes: b.duration_minutes}}
    )
    |> Repo.all(@repo_opts)
    |> Enum.group_by(fn {plan_id, name, _block} -> {plan_id, name} end, &elem(&1, 2))
    |> Enum.sort_by(fn {{plan_id, _name}, _blocks} -> Map.get(ranks, plan_id, 0) end)
    |> Enum.map(fn {{plan_id, name}, blocks} ->
      %{plan_id: plan_id, name: name, blocks: blocks}
    end)
  end

  # Template names in the user's content language; own exercises keep their text (R-09).
  defp localize_names(rows, locale) do
    exercises =
      rows
      |> Enum.map(fn {_block, exercise, _category} -> exercise end)
      |> Templates.localize(Languages.content(locale))

    rows
    |> Enum.zip(exercises)
    |> Enum.map(fn {{block, _exercise, category}, exercise} -> {block, exercise, category} end)
  end

  defp user_locale(user_id) do
    Repo.one(
      from(u in Fretmonk.Accounts.User, where: u.id == ^user_id, select: u.locale),
      @repo_opts
    )
  end

  defp localized_exercise(%Exercise{} = exercise, user_id),
    do: Templates.localize(exercise, Languages.content(user_locale(user_id)))

  # The stored tablatures ride on the block's own query row; `nil` when no tablature has a note,
  # otherwise the whole ordered list, blank variations included (practice-payload.md § 1).
  defp with_tablatures(row) do
    {tab, row} = Map.split(row, [:tuning, :tablatures])
    tablatures = if Tablature.has_notes?(tab), do: Tablature.to_payload(tab).tablatures
    row |> Map.put(:tuning, tab.tuning) |> Map.put(:tablatures, tablatures)
  end

  # The stored diagram plus the exercise tuning (contracts/practice-payload.md § 1); `nil` for Blank.
  defp with_fretboard(row) do
    row
    |> Map.put(:fretboard, Fretboard.to_payload(row.fretboard, row.tuning))
    |> Map.update!(:chord_label_mode, &ChordLabelMode.read/1)
  end

  # One query for all the blocks' exercises, grouped here (no N+1). Only exercises of the
  # scope's own plan blocks are asked for, so foreign clips are unreachable.
  defp with_clips([]), do: []

  defp with_clips(blocks) do
    ids = blocks |> Enum.map(& &1.exercise_id) |> Enum.uniq()

    by_exercise =
      from(c in VideoClip,
        where: c.exercise_id in ^ids,
        order_by: [asc: c.exercise_id, asc: c.position],
        select:
          {c.exercise_id,
           %{
             id: c.id,
             video_id: c.video_id,
             start_seconds: c.start_seconds,
             end_seconds: c.end_seconds,
             name: c.name,
             loop: c.loop
           }}
      )
      |> Repo.all(@repo_opts)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

    Enum.map(blocks, &Map.put(&1, :clips, Map.get(by_exercise, &1.exercise_id, [])))
  end

  # Same shape as `with_clips/1`: one grouped query over the scope's own blocks' exercises.
  defp with_audio([]), do: []

  defp with_audio(blocks) do
    ids = blocks |> Enum.map(& &1.exercise_id) |> Enum.uniq()

    by_exercise =
      from(a in AudioItem,
        where: a.exercise_id in ^ids,
        order_by: [asc: a.exercise_id, asc: a.position],
        select:
          {a.exercise_id,
           %{
             id: a.id,
             url: a.url,
             start_seconds: a.start_seconds,
             end_seconds: a.end_seconds,
             name: a.name,
             kind: a.kind,
             loop: a.loop
           }}
      )
      |> Repo.all(@repo_opts)
      |> Enum.group_by(&elem(&1, 0), fn {_id, item} ->
        Map.put(item, :domain, AudioLink.domain(item.url))
      end)

    Enum.map(blocks, &Map.put(&1, :audio, Map.get(by_exercise, &1.exercise_id, [])))
  end

  @doc "Number of blocks of each weekday `1..7`, summed over the active plans; all zeros without one."
  def day_counts(%Scope{user: user}) do
    zeros = Map.new(Day.all(), &{&1, 0})
    active_ids = user.id |> effective_active_ids() |> MapSet.to_list()

    counts =
      from(b in Block,
        join: p in Plan,
        on: p.id == b.plan_id,
        where: p.user_id == ^user.id and p.id in ^active_ids,
        group_by: b.day,
        select: {b.day, count(b.id)}
      )
      |> Repo.all(@repo_opts)
      |> Map.new()

    Map.merge(zeros, counts)
  end

  @doc """
  Totals of a snapshot: minutes of the week and of each day, days with study and the days
  strictly above four hours (R-15). The oracle the tests compare the client against.
  """
  def totals(%{blocks: blocks}) do
    per_day =
      Enum.reduce(
        blocks,
        %{},
        &Map.update(&2, &1.day, &1.duration_minutes, fn m -> m + &1.duration_minutes end)
      )

    days = Map.new(Day.all(), &{&1, Map.get(per_day, &1, 0)})

    %{
      week_minutes: days |> Map.values() |> Enum.sum(),
      study_days: Enum.count(days, fn {_day, minutes} -> minutes > 0 end),
      days: days,
      over_limit: for({day, minutes} <- Enum.sort(days), minutes > @over_limit_minutes, do: day)
    }
  end

  @doc """
  Creates a plan named `name` (or the catalog default for `:default`), at most once per
  `request_id`. It becomes active only when the user has no active plan (R-02, R-03).

  Returns `{:ok, %{plan: plan, activated: boolean, duplicate: boolean}}`,
  `{:invalid, errors}`, `{:limit, %{limit: max, count: count}}` or `:gone`.
  """
  def create_plan(%Scope{user: user}, request_id, name) do
    name = if name == :default, do: gettext("plan.default_name"), else: name

    with_request(user.id, request_id, "create", fn ->
      count =
        Repo.aggregate(from(p in Plan, where: p.user_id == ^user.id), :count, :id, @repo_opts)

      max = Entitlements.limit(Entitlements.for_user_id(user.id), :plans)

      if Entitlements.at_limit?(count, max) do
        {:limit, %{limit: max, count: count}}
      else
        active = active_count(%Scope{user: user}) == 0

        case Repo.insert(Plan.create_changeset(user.id, name, active), @repo_opts) do
          {:ok, plan} ->
            plan = if active, do: place_last(plan, user.id), else: plan
            {:ok, %{plan: plan, activated: active}, %{plan_id: plan.id}}

          {:error, changeset} ->
            {:invalid, changeset_errors(changeset, :name)}
        end
      end
    end)
  end

  # An activated plan goes last in a saved order (FR-014): max position of the owner's other
  # active plans + 1. Without a saved order it keeps `NULL` and name order applies. Runs inside
  # the ledger transaction, which holds the user row lock, so positions cannot collide.
  defp place_last(%Plan{} = plan, user_id) do
    custom? =
      Repo.one(
        from(u in Fretmonk.Accounts.User, where: u.id == ^user_id, select: u.custom_plan_order),
        @repo_opts
      ) == true

    if custom? do
      last =
        Repo.one(
          from(p in Plan,
            where: p.user_id == ^user_id and p.active and p.id != ^plan.id,
            select: max(p.order_position)
          ),
          @repo_opts
        )

      position = (last || 0) + 1

      from(p in Plan, where: p.id == ^plan.id)
      |> Repo.update_all([set: [order_position: position]], @repo_opts)

      %{plan | order_position: position}
    else
      plan
    end
  end

  @doc """
  Renames `plan_id` to `name`, at most once per `request_id`. Blocks and `active` are kept;
  `updated_at` is touched (R-11).

  Returns `{:ok, %{plan: plan, duplicate: boolean}}`, `{:invalid, %{name: key}}`,
  `{:read_only, :plan, %{limit: n}}` (Free, outside the editable set) or `:gone`.
  """
  def rename_plan(%Scope{user: user}, request_id, plan_id, name) do
    with_request(user.id, request_id, "rename", fn ->
      with {:ok, plan_id} <- Ecto.UUID.cast(plan_id),
           %Plan{} = plan <-
             Repo.one(
               from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user.id),
               @repo_opts
             ) do
        with :ok <- refuse_read_only(user.id, plan) do
          plan
          |> Plan.name_changeset(%{name: name})
          |> Ecto.Changeset.force_change(:updated_at, DateTime.utc_now())
          |> Repo.update(@repo_opts)
          |> case do
            {:ok, plan} -> {:ok, %{plan: plan}, %{plan_id: plan.id}}
            {:error, changeset} -> {:invalid, changeset_errors(changeset, :name)}
          end
        end
      else
        _ -> :gone
      end
    end)
  end

  @doc """
  Copies `plan_id` with all its blocks, tools and notes, at most once per `request_id`
  (R-09). The copy is inactive, `origin: :own`, named `plan.copy_name` shortened to the
  name limit; sessions and tempo history are not copied.

  Returns `{:ok, %{plan: plan, duplicate: boolean}}`, `{:limit, %{limit: max, count: count}}` or `:gone`.
  """
  def duplicate_plan(%Scope{user: user}, request_id, plan_id) do
    with_request(user.id, request_id, "duplicate", fn ->
      with {:ok, plan_id} <- Ecto.UUID.cast(plan_id),
           %Plan{} = source <-
             Repo.one(
               from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user.id),
               @repo_opts
             ) do
        count =
          Repo.aggregate(from(p in Plan, where: p.user_id == ^user.id), :count, :id, @repo_opts)

        max = Entitlements.limit(Entitlements.for_user_id(user.id), :plans)

        if Entitlements.at_limit?(count, max) do
          {:limit, %{limit: max, count: count}}
        else
          name = copy_name(source.name)
          copy = Repo.insert!(Plan.create_changeset(user.id, name, false), @repo_opts)
          copy_blocks(source.id, copy.id)
          {:ok, %{plan: copy}, %{plan_id: copy.id}}
        end
      else
        _ -> :gone
      end
    end)
  end

  # One statement copies every block value; `tools` is an array value, never shared.
  defp copy_blocks(source_id, copy_id) do
    Repo.query!(
      """
      INSERT INTO plan_blocks (id, plan_id, exercise_id, day, position, duration_minutes,
                               start_bpm, target_bpm, tools, notes, inserted_at, updated_at)
      SELECT gen_random_uuid(), $2, exercise_id, day, position, duration_minutes,
             start_bpm, target_bpm, array_remove(tools, 'fretboard_scales'), notes, now(), now()
      FROM plan_blocks WHERE plan_id = $1
      """,
      [Ecto.UUID.dump!(source_id), Ecto.UUID.dump!(copy_id)],
      @repo_opts
    )
  end

  # "Copy of <name>", dropping whole graphemes from the end until it fits the name limit.
  defp copy_name(name) do
    name
    |> then(&gettext("plan.copy_name", name: &1))
    |> String.graphemes()
    |> shorten_graphemes()
  end

  defp shorten_graphemes(graphemes) do
    name = Enum.join(graphemes)

    if length(String.to_charlist(name)) <= @max_name_length do
      String.trim(name)
    else
      graphemes |> Enum.drop(-1) |> shorten_graphemes()
    end
  end

  defp origin(%Plan{origin: kind} = plan) when kind in [:gallery, :community],
    do: %{key: plan.source_key, title: plan.source_title, author: plan.source_author}

  defp origin(%Plan{}), do: nil

  @doc "Whether the user owns a plan copied from the ready-made plan `key`."
  def copied_from_gallery?(%Scope{user: user}, key) when is_binary(key) do
    Repo.exists?(
      from(p in Plan, where: p.user_id == ^user.id and p.source_key == ^key),
      @repo_opts
    )
  end

  def copied_from_gallery?(%Scope{}, _key), do: false

  @doc """
  Copies the listed ready-made plan `key` into the scope user's account, at most once per
  `request_id`, in one transaction (contracts/contexts.md § 1). The copy is inactive, carries its
  origin, and gets its own exercises (one per distinct template) and blocks.

  Returns `{:ok, %{plan: plan, exercises_count: k, duplicate: boolean}}`,
  `{:already_copied, %{title: title}}` (unless `again: true`), `{:error, :not_found}`,
  `{:rate_limited, minutes}`, `{:limit, %{limit: max, count: count}}`, `{:invalid, errors}`, `:gone` or `:failed` (a database error, rolled back).
  """
  def copy_ready_plan(%Scope{user: user}, request_id, key, opts \\ []) do
    again? = Keyword.get(opts, :again, false)

    result =
      with_request(user.id, request_id, "copy", fn ->
        with :ok <- check_copy_rate(user.id, request_id),
             :ok <- check_plan_limit(user.id),
             {:ok, source} <- Gallery.fetch_for_copy(key, Languages.content(user.locale)) do
          if not again? and already_copied?(user.id, :gallery, source.key) do
            {:already_copied, %{title: source.title}}
          else
            payload = insert_copy(user.id, source, :gallery)
            {:ok, payload, %{plan_id: payload.plan.id}}
          end
        end
      end)

    # Measured only after the commit, and only for a copy this call created (feature 029).
    case result do
      {:ok, %{duplicate: false}} ->
        Metrics.record(user.id, :plan_copied, DateTime.to_date(DateTime.utc_now()))

      _ ->
        :ok
    end

    result
  rescue
    # The transaction has rolled back: nothing was added, and the same request id may be retried.
    _error -> :failed
  end

  @doc """
  Copies the live publication `publication_id` into the scope user's account, with the same
  rules, results and shared `copy` rate limit as `copy_ready_plan/4` (contracts/contexts.md
  § 4). The copy is inactive with `origin: :community`; its exercises carry no template.
  """
  def copy_publication(%Scope{user: user}, request_id, publication_id, opts \\ []) do
    again? = Keyword.get(opts, :again, false)

    result =
      with_request(user.id, request_id, "copy", fn ->
        with :ok <- check_copy_rate(user.id, request_id),
             :ok <- check_plan_limit(user.id),
             {:ok, source} <- Gallery.fetch_publication_for_copy(publication_id) do
          if not again? and already_copied?(user.id, :community, source.key) do
            {:already_copied, %{title: source.title}}
          else
            payload = insert_copy(user.id, source, :community)
            {:ok, payload, %{plan_id: payload.plan.id}}
          end
        end
      end)

    case result do
      {:ok, %{duplicate: false}} ->
        Metrics.record(user.id, :plan_copied, DateTime.to_date(DateTime.utc_now()))

      _ ->
        :ok
    end

    result
  rescue
    _error -> :failed
  end

  # At most @copy_rate_max committed `copy` ledger rows per @copy_rate_window_s (R-05). Refusals and
  # failures roll back, so only successful copies are counted. The user-row lock serialises this.
  defp check_copy_rate(user_id, request_id) do
    now = Clock.utc_now()
    since = DateTime.add(now, -@copy_rate_window_s, :second)

    {count, oldest} =
      Repo.one(
        from(c in Change,
          where:
            c.user_id == ^user_id and c.action == "copy" and c.inserted_at > ^since and
              c.id != ^request_id,
          select: {count(c.id), min(c.inserted_at)}
        ),
        @repo_opts
      )

    if count >= @copy_rate_max do
      free_at = oldest |> DateTime.truncate(:second) |> DateTime.add(@copy_rate_window_s, :second)
      {:rate_limited, max(1, ceil(DateTime.diff(free_at, now, :millisecond) / 60_000))}
    else
      :ok
    end
  end

  # The user's plan count against the plan limit of the stored tier, the same rule as create/duplicate.
  defp check_plan_limit(user_id) do
    count = Repo.aggregate(from(p in Plan, where: p.user_id == ^user_id), :count, :id, @repo_opts)
    max = Entitlements.limit(Entitlements.for_user_id(user_id), :plans)
    if Entitlements.at_limit?(count, max), do: {:limit, %{limit: max, count: count}}, else: :ok
  end

  defp already_copied?(user_id, kind, key) do
    Repo.exists?(
      from(p in Plan,
        where: p.user_id == ^user_id and p.origin == ^kind and p.source_key == ^key
      ),
      @repo_opts
    )
  end

  # A copied exercise keeps the source's mode; sources that carry none (a snapshot written
  # before the mode existed) read as notes.
  defp copied_label_mode(template) do
    if ChordLabelMode.read(Map.get(template, :chord_label_mode)) == "intervals",
      do: :intervals,
      else: :notes
  end

  # A copy arrives whole whatever the tier (068, FR-007): the exercise rows, their embedded
  # tablatures, chords and fretboard, and the clips and audio items are written with `insert_all`,
  # never through `Exercise.changeset/3`, so no per-exercise limit and no own-exercise limit applies.
  # `source_key` is set here and nowhere else (`Exercise.changeset/3` does not cast it), which is
  # what keeps a copy outside `Exercises.count_own_exercises/1`. Only the plan limit is checked,
  # before this runs, by `check_plan_limit/1`.
  defp insert_copy(user_id, source, kind) do
    now = DateTime.utc_now()

    origin = %{
      source_key: source.key,
      source_title: source.title,
      source_author: if(kind == :community, do: source.author_name, else: "team")
    }

    taken =
      from(e in Exercise, where: e.user_id == ^user_id, select: e.name_key)
      |> Repo.all(@repo_opts)
      |> MapSet.new()

    template_by_id = Map.new(source.templates, &{&1.id, &1})

    ordered =
      Enum.map(ReadyCopy.distinct_templates(source.blocks), &Map.fetch!(template_by_id, &1))

    names = ReadyCopy.assign_names(ordered, taken, copy_mark(kind))
    copies = Map.new(ordered, &{&1.id, Ecto.UUID.generate()})

    exercise_rows =
      Enum.map(ordered, fn template ->
        name = Map.fetch!(names, template.id)

        Map.merge(origin, %{
          id: Map.fetch!(copies, template.id),
          user_id: user_id,
          template_id: if(kind == :gallery, do: template.id),
          name: name,
          name_key: NameKey.normalize(name),
          category: template.category,
          default_duration_minutes: template.default_duration_minutes,
          default_start_bpm: template.default_start_bpm,
          default_target_bpm: template.default_target_bpm,
          instructions: template.instructions,
          tuning: template.tuning,
          fretboard: template.fretboard,
          chords: template.chords || [],
          chord_label_mode: copied_label_mode(template),
          tablatures: template.tablatures,
          lock_version: 1,
          listed: false,
          inserted_at: now,
          updated_at: now
        })
      end)

    Repo.insert_all(Exercise, exercise_rows, @repo_opts)
    copy_media(kind, copies, ordered, now)
    FaultInjection.maybe_fail!(:plan_copy_exercises, user_id)

    plan =
      Repo.insert!(Plan.copy_changeset(user_id, source.title, origin, kind), @repo_opts)

    FaultInjection.maybe_fail!(:plan_copy_plan, user_id)

    block_rows =
      source.blocks
      |> ReadyCopy.positions()
      |> Enum.map(fn block ->
        %{
          id: Ecto.UUID.generate(),
          plan_id: plan.id,
          exercise_id: Map.fetch!(copies, block.template_id),
          day: block.day,
          position: block.position,
          duration_minutes: block.duration_minutes,
          start_bpm: block.start_bpm,
          target_bpm: block.target_bpm,
          tools: Tool.readable(block.tools),
          notes: "",
          inserted_at: now,
          updated_at: now
        }
      end)

    Repo.insert_all(Block, block_rows, @repo_opts)
    FaultInjection.maybe_fail!(:plan_copy_blocks, user_id)

    %{plan: plan, exercises_count: length(exercise_rows)}
  end

  defp copy_mark(:gallery), do: gettext("plan.copy.team_mark")
  defp copy_mark(:community), do: gettext("plan.copy.community_mark")

  # A team template's material is read from its rows; a publication carries its own inline.
  defp copy_media(:gallery, copies, _ordered, now) do
    copy_clips(copies, now)
    copy_audio(copies, now)
  end

  defp copy_media(:community, copies, ordered, now) do
    clips =
      for template <- ordered, clip <- template.clips do
        %{
          id: Ecto.UUID.generate(),
          exercise_id: Map.fetch!(copies, template.id),
          position: clip.position,
          video_id: clip.video_id,
          start_seconds: clip.start_seconds,
          end_seconds: clip.end_seconds,
          name: clip.name,
          loop: clip.loop,
          inserted_at: now,
          updated_at: now
        }
      end

    audio =
      for template <- ordered, item <- template.audio_items do
        %{
          id: Ecto.UUID.generate(),
          exercise_id: Map.fetch!(copies, template.id),
          position: item.position,
          url: item.url,
          start_seconds: item.start_seconds,
          end_seconds: item.end_seconds,
          name: item.name,
          kind: item.kind,
          loop: item.loop,
          inserted_at: now,
          updated_at: now
        }
      end

    if clips != [], do: Repo.insert_all(VideoClip, clips, @repo_opts)
    if audio != [], do: Repo.insert_all(AudioItem, audio, @repo_opts)
  end

  # Each clip of a template is copied for the user's exercise.
  defp copy_clips(copies, now) do
    template_ids = Map.keys(copies)

    rows =
      from(c in VideoClip, where: c.exercise_id in ^template_ids)
      |> Repo.all(@repo_opts)
      |> Enum.map(fn clip ->
        %{
          id: Ecto.UUID.generate(),
          exercise_id: Map.fetch!(copies, clip.exercise_id),
          position: clip.position,
          video_id: clip.video_id,
          start_seconds: clip.start_seconds,
          end_seconds: clip.end_seconds,
          name: clip.name,
          loop: clip.loop,
          inserted_at: now,
          updated_at: now
        }
      end)

    if rows != [], do: Repo.insert_all(VideoClip, rows, @repo_opts)
  end

  defp copy_audio(copies, now) do
    template_ids = Map.keys(copies)

    rows =
      from(a in AudioItem, where: a.exercise_id in ^template_ids)
      |> Repo.all(@repo_opts)
      |> Enum.map(fn item ->
        %{
          id: Ecto.UUID.generate(),
          exercise_id: Map.fetch!(copies, item.exercise_id),
          position: item.position,
          url: item.url,
          start_seconds: item.start_seconds,
          end_seconds: item.end_seconds,
          name: item.name,
          kind: item.kind,
          loop: item.loop,
          inserted_at: now,
          updated_at: now
        }
      end)

    if rows != [], do: Repo.insert_all(AudioItem, rows, @repo_opts)
  end

  @doc """
  Adds `plan_id` to the user's active set (bounded by the active-plan limit), at most once per
  `request_id` (R-01, R-02). Other plans are untouched. Activating an active plan is a no-op
  success, even at the limit; `updated_at` is untouched. An inactive plan with the set full is
  refused and the request is not recorded (FR-024a).

  Returns `{:ok, %{plan: plan, duplicate: boolean}}`, `{:limit, :active_plans}`,
  `{:invalid, errors}` or `:gone`.
  """
  def activate_plan(%Scope{user: user}, request_id, plan_id) do
    with_request(user.id, request_id, "activate", fn ->
      with {:ok, plan_id} <- Ecto.UUID.cast(plan_id),
           %Plan{} = plan <-
             Repo.one(
               from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user.id),
               @repo_opts
             ) do
        {effective, hidden} = split_active(user.id)
        limit = Entitlements.limit(Entitlements.for_user_id(user.id), :active_plans)

        cond do
          Enum.any?(effective, &(&1.id == plan.id)) ->
            {:ok, %{plan: plan}, %{plan_id: plan.id}}

          Entitlements.at_limit?(length(effective), limit) ->
            {:limit, :active_plans}

          true ->
            # The activation as the user saw it is stored first: plans hidden by the tier go
            # inactive (R-05).
            deactivate_hidden(hidden)

            from(p in Plan, where: p.id == ^plan.id)
            |> Repo.update_all([set: [active: true]], @repo_opts)

            plan = place_last(%{plan | active: true}, user.id)

            {:ok, %{plan: plan}, %{plan_id: plan.id}}
        end
      else
        _ -> :gone
      end
    end)
  end

  @doc """
  Removes `plan_id` from the active set, at most once per `request_id` (R-02). Deactivating an
  inactive plan is a no-op success; other plans are untouched.

  Returns `{:ok, %{plan: plan, duplicate: boolean}}`, `{:invalid, errors}` or `:gone`.
  """
  def deactivate_plan(%Scope{user: user}, request_id, plan_id) do
    with_request(user.id, request_id, "deactivate", fn ->
      with {:ok, plan_id} <- Ecto.UUID.cast(plan_id),
           %Plan{} = plan <-
             Repo.one(
               from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user.id),
               @repo_opts
             ) do
        # Hidden stored-active plans are stored as inactive with the plan (R-05).
        if plan.active do
          {_effective, hidden} = split_active(user.id)
          deactivate_hidden([plan | hidden])
        end

        {:ok, %{plan: %{plan | active: false, order_position: nil}}, %{plan_id: plan.id}}
      else
        _ -> :gone
      end
    end)
  end

  # Stores `active = false, order_position = nil` for `plans`; no-op for an empty list.
  defp deactivate_hidden([]), do: :ok

  defp deactivate_hidden(plans) do
    ids = plans |> Enum.map(& &1.id) |> Enum.uniq()

    from(p in Plan, where: p.id in ^ids)
    |> Repo.update_all([set: [active: false, order_position: nil]], @repo_opts)

    :ok
  end

  @doc """
  Moves the active plan `plan_id` one step `"up"` or `"down"` in plan order, at most once per
  `request_id` (FR-007). Without a saved order the name order is saved first, with the move
  applied (FR-006a). Refusals write nothing and are not recorded.

  Returns `{:ok, %{order: [plan_id], plan_id: id, position: pos, count: n, duplicate: boolean}}`,
  `{:stale, :inactive}`, `{:stale, :edge}`, `{:invalid, errors}` or `:gone`.
  """
  def move_plan(%Scope{user: user} = scope, request_id, plan_id, direction) do
    with {:ok, direction} <- cast_move_direction(direction) do
      with_request(user.id, request_id, "move", fn ->
        with {:ok, plan_id} <- Ecto.UUID.cast(plan_id),
             %Plan{} = plan <-
               Repo.one(
                 from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user.id),
                 @repo_opts
               ) do
          do_move_plan(scope, plan, direction)
        else
          _ -> :gone
        end
      end)
    end
  end

  defp cast_move_direction(direction) when direction in ["up", "down"], do: {:ok, direction}
  defp cast_move_direction(_), do: {:invalid, %{direction: "plans.error.move_invalid"}}

  defp do_move_plan(%Scope{user: user} = scope, %Plan{} = plan, direction) do
    order = Enum.map(list_active_plans(scope), & &1.id)

    # A plan the tier hides is stored-active but not effectively active: nothing to move.
    case Enum.find_index(order, &(&1 == plan.id)) do
      nil -> {:stale, :inactive}
      index -> move_in_order(user, plan, order, index, direction)
    end
  end

  defp move_in_order(user, %Plan{} = plan, order, index, direction) do
    target = if direction == "up", do: index - 1, else: index + 1

    if target < 0 or target >= length(order) do
      {:stale, :edge}
    else
      new_order =
        order
        |> List.replace_at(index, Enum.at(order, target))
        |> List.replace_at(target, plan.id)

      new_order
      |> Enum.with_index(1)
      |> Enum.each(fn {id, position} ->
        from(p in Plan, where: p.id == ^id and p.user_id == ^user.id)
        |> Repo.update_all([set: [order_position: position]], @repo_opts)
      end)

      from(u in Fretmonk.Accounts.User, where: u.id == ^user.id)
      |> Repo.update_all([set: [custom_plan_order: true]], @repo_opts)

      {:ok, %{order: new_order, plan_id: plan.id, position: target + 1, count: length(order)},
       %{plan_id: plan.id, order: new_order}}
    end
  end

  @doc """
  Deletes `plan_id` with its blocks, at most once per `request_id` (R-08). Completed sessions
  and day states are kept with a `NULL` plan; no other plan changes.

  Returns `{:ok, %{plan_id: id, was_active: boolean, active_left: non_neg_integer,
  duplicate: boolean}}` or `:gone`.
  """
  def delete_plan(%Scope{user: user} = scope, request_id, plan_id) do
    with_request(user.id, request_id, "delete", fn ->
      with {:ok, plan_id} <- Ecto.UUID.cast(plan_id),
           %Plan{} = plan <-
             Repo.one(
               from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user.id),
               @repo_opts
             ) do
        Publications.withdraw_for_plan_deletion!(plan.id)
        Repo.delete!(plan, @repo_opts)

        active_left = active_count(scope)

        {:ok, %{plan_id: plan.id, was_active: plan.active, active_left: active_left},
         %{plan_id: plan.id, was_active: plan.active, active_left: active_left}}
      else
        _ -> :gone
      end
    end)
  end

  # The shared ledger transaction (`Plans.Ledger`), with this module's replays.
  defp with_request(user_id, request_id, action, fun),
    do: Ledger.run(user_id, request_id, action, fun, &replay/3)

  defp replay(user_id, "create", %{"plan_id" => plan_id}) do
    case Repo.one(from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user_id), @repo_opts) do
      nil -> Repo.rollback(:gone)
      plan -> %{plan: plan, activated: plan.active, duplicate: true}
    end
  end

  defp replay(user_id, "rename", %{"plan_id" => plan_id}) do
    case Repo.one(from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user_id), @repo_opts) do
      nil -> Repo.rollback(:gone)
      plan -> %{plan: plan, duplicate: true}
    end
  end

  defp replay(user_id, "duplicate", %{"plan_id" => plan_id}) do
    case Repo.one(from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user_id), @repo_opts) do
      nil -> Repo.rollback(:gone)
      plan -> %{plan: plan, duplicate: true}
    end
  end

  defp replay(user_id, action, %{"plan_id" => plan_id})
       when action in ["activate", "deactivate"] do
    case Repo.one(from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user_id), @repo_opts) do
      nil -> Repo.rollback(:gone)
      plan -> %{plan: plan, duplicate: true}
    end
  end

  # A repeated move changes nothing: the answer is the current order.
  defp replay(user_id, "move", %{"plan_id" => plan_id}) do
    scope = %Scope{user: %{id: user_id}}
    order = Enum.map(list_active_plans(scope), & &1.id)

    case Enum.find_index(order, &(&1 == plan_id)) do
      nil ->
        Repo.rollback(:gone)

      index ->
        %{
          order: order,
          plan_id: plan_id,
          position: index + 1,
          count: length(order),
          duplicate: true
        }
    end
  end

  # The plan is gone by design: the stored outcome is the answer.
  defp replay(_user_id, "delete", %{"plan_id" => plan_id, "was_active" => was_active} = result),
    do: %{
      plan_id: plan_id,
      was_active: was_active,
      active_left: Map.get(result, "active_left", 0),
      duplicate: true
    }

  defp replay(user_id, "copy", %{"plan_id" => plan_id}) do
    case Repo.one(from(p in Plan, where: p.id == ^plan_id and p.user_id == ^user_id), @repo_opts) do
      nil ->
        Repo.rollback(:gone)

      plan ->
        count =
          Repo.one(
            from(b in Block,
              where: b.plan_id == ^plan.id,
              select: count(b.exercise_id, :distinct)
            ),
            @repo_opts
          )

        %{plan: plan, exercises_count: count, duplicate: true}
    end
  end

  defp replay(_user_id, _action, _result), do: Repo.rollback(:gone)

  @doc """
  Applies one client change atomically and at most once (R-03, R-08).

  Returns `{:ok, payload}`, `{:invalid, errors}`, `{:full, day}`, `{:unavailable, direction}`,
  `{:read_only, :plan, %{limit: n}}` (the plan is outside the editable set: Free, over the limit),
  `:gone` or `:plan_gone` (the change's plan is malformed, missing or foreign). Database failures raise so the caller can ask the client to retry.
  """
  def apply_change(%Scope{user: user}, change) when is_map(change) do
    FaultInjection.maybe_fail!(:plan_change, user.id)

    result =
      Repo.transaction(
        fn ->
          with {:ok, change_id} <- cast_id(Map.get(change, "id"), :id),
               {:ok, plan} <- lock_plan(user.id, Map.get(change, "plan_id")),
               :ok <- record_change(change_id, user.id),
               :ok <- refuse_read_only(user.id, plan) do
            dispatch(plan, change)
          else
            {:duplicate, payload} -> payload
            other -> Repo.rollback(other)
          end
        end,
        @repo_opts
      )

    case result do
      {:ok, {:ok, payload}} -> {:ok, payload}
      {:ok, payload} -> {:ok, payload}
      {:error, reply} -> reply
    end
  end

  def apply_change(%Scope{}, _change), do: {:invalid, %{change: "plan.error.change_invalid"}}

  @doc """
  Rewrites the positions of `day` to be contiguous `0..n-1` keeping the stored order.

  Safe inside a transaction because the unique index on `(plan_id, day, position)` is
  deferred.
  """
  def renumber_day(plan_id, day) do
    Repo.query!(
      """
      UPDATE plan_blocks AS b SET position = r.rn
      FROM (
        SELECT id, (row_number() OVER (ORDER BY position) - 1) AS rn
        FROM plan_blocks WHERE plan_id = $1 AND day = $2
      ) AS r
      WHERE b.id = r.id AND b.position <> r.rn
      """,
      [Ecto.UUID.dump!(plan_id), day],
      @repo_opts
    )

    :ok
  end

  @doc "The maximum number of blocks on one day (FR-022)."
  def max_blocks_per_day, do: Entitlements.safety(:blocks_per_day)

  # Ops are added per story as clauses of `run_op/3`; anything else is refused and never
  # resent (contracts/plans-context.md).
  defp dispatch(plan, change) do
    case run_op(Map.get(change, "op"), plan, change) do
      {:ok, payload} ->
        Repo.update_all(from(p in Plan, where: p.id == ^plan.id),
          set: [updated_at: DateTime.utc_now()]
        )

        {:ok, payload}

      reply ->
        Repo.rollback(reply)
    end
  end

  defp run_op("add", %Plan{} = plan, change) do
    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, exercise_id} <- cast_id(Map.get(change, "exercise_id"), :exercise_id),
         {:ok, day} <- cast_day(Map.get(change, "day")),
         {:ok, exercise} <- fetch_exercise(plan, exercise_id),
         :ok <- ensure_room(plan.id, day),
         :ok <- ensure_new_block(block_id) do
      block =
        Repo.insert!(
          %Block{
            id: block_id,
            plan_id: plan.id,
            exercise_id: exercise.id,
            day: day,
            position: day_count(plan.id, day),
            duration_minutes: exercise.default_duration_minutes,
            start_bpm: exercise.default_start_bpm,
            target_bpm: exercise.default_target_bpm,
            tools: [],
            notes: ""
          },
          @repo_opts
        )

      exercise = localized_exercise(exercise, plan.user_id)
      {:ok, %{block: block_view(block, exercise.name, exercise.category, exercise.team_key)}}
    end
  end

  @update_fields ~w(duration_minutes start_bpm target_bpm notes)

  defp run_op("update", %Plan{} = plan, change) do
    field = Map.get(change, "field")

    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, field} <- cast_field(field),
         {:ok, block} <- fetch_block(plan, block_id) do
      # `force: true` touches `updated_at` even when the value is unchanged.
      block
      |> Block.values_changeset(%{field => Map.get(change, "value")})
      |> Repo.update([force: true] ++ @repo_opts)
      |> case do
        {:ok, _block} -> {:ok, %{}}
        {:error, changeset} -> {:invalid, changeset_errors(changeset, field)}
      end
    end
  end

  defp run_op("set_tool", %Plan{} = plan, change) do
    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, tool} <- cast_tool(Map.get(change, "tool")),
         {:ok, on} <- cast_on(Map.get(change, "on")),
         {:ok, block} <- fetch_block(plan, block_id),
         :ok <- ensure_tool_allowed(plan, block, tool, on) do
      tools = if on, do: Enum.uniq(block.tools ++ [tool]), else: List.delete(block.tools, tool)

      block
      |> Ecto.Changeset.change(tools: tools)
      |> Repo.update([force: true] ++ @repo_opts)
      |> case do
        {:ok, _block} -> {:ok, %{}}
        {:error, _changeset} -> {:invalid, %{tool: "plan.error.tool_unavailable"}}
      end
    end
  end

  @directions ~w(up down prev_day next_day)

  defp run_op("move", %Plan{} = plan, change) do
    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, direction} <- cast_direction(Map.get(change, "direction")),
         {:ok, block} <- fetch_block(plan, block_id) do
      move_block(plan, block, direction)
    end
  end

  defp run_op("duplicate", %Plan{} = plan, change) do
    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, new_id} <- cast_id(Map.get(change, "new_block_id"), :new_block_id),
         {:ok, source} <- fetch_block(plan, block_id),
         :ok <- ensure_room(plan.id, source.day),
         :ok <- ensure_new_block(new_id) do
      from(b in Block,
        where: b.plan_id == ^plan.id and b.day == ^source.day and b.position > ^source.position
      )
      |> Repo.update_all([inc: [position: 1]], @repo_opts)

      copy =
        Repo.insert!(
          %Block{
            id: new_id,
            plan_id: plan.id,
            exercise_id: source.exercise_id,
            day: source.day,
            position: source.position + 1,
            duration_minutes: source.duration_minutes,
            start_bpm: source.start_bpm,
            target_bpm: source.target_bpm,
            tools: Tool.readable(source.tools),
            notes: source.notes
          },
          @repo_opts
        )

      exercise =
        Exercise |> Repo.get!(copy.exercise_id, @repo_opts) |> localized_exercise(plan.user_id)

      {:ok, %{block: block_view(copy, exercise.name, exercise.category, exercise.team_key)}}
    end
  end

  defp run_op("remove", %Plan{} = plan, change) do
    with {:ok, block_id} <- cast_id(Map.get(change, "block_id"), :block_id),
         {:ok, block} <- fetch_block(plan, block_id) do
      Repo.delete!(block, @repo_opts)
      renumber_day(plan.id, block.day)
      {:ok, %{}}
    end
  end

  defp run_op(_op, %Plan{}, _change),
    do: Repo.rollback({:invalid, %{op: "plan.error.change_invalid"}})

  defp cast_direction(direction) when direction in @directions, do: {:ok, direction}
  defp cast_direction(_), do: {:invalid, %{direction: "plan.error.change_invalid"}}

  # Positional moves act on the stored order, whatever the client believed (FR-023).
  defp move_block(plan, block, direction) when direction in ["up", "down"] do
    ids =
      from(b in Block,
        where: b.plan_id == ^plan.id and b.day == ^block.day,
        order_by: [asc: b.position],
        select: b.id
      )
      |> Repo.all(@repo_opts)

    index = Enum.find_index(ids, &(&1 == block.id))
    target = if direction == "up", do: index - 1, else: index + 1

    if target < 0 or target >= length(ids) do
      {:unavailable, direction}
    else
      neighbour = Enum.at(ids, target)

      [{block.id, target}, {neighbour, index}]
      |> Enum.each(fn {id, position} ->
        Repo.update_all(
          from(b in Block, where: b.id == ^id),
          [set: [position: position]],
          @repo_opts
        )
      end)

      {:ok, %{}}
    end
  end

  defp move_block(plan, block, direction) do
    destination = if direction == "prev_day", do: block.day - 1, else: block.day + 1

    cond do
      not Day.valid?(destination) ->
        {:unavailable, direction}

      day_count(plan.id, destination) >= Entitlements.safety(:blocks_per_day) ->
        {:full, destination}

      true ->
        Repo.update_all(
          from(b in Block, where: b.id == ^block.id),
          [set: [day: destination, position: day_count(plan.id, destination)]],
          @repo_opts
        )

        renumber_day(plan.id, block.day)
        {:ok, %{}}
    end
  end

  defp cast_field(field) when field in @update_fields, do: {:ok, String.to_existing_atom(field)}
  defp cast_field(_), do: {:invalid, %{field: "plan.error.change_invalid"}}

  defp cast_tool(tool) do
    case Tool.cast_settable(tool) do
      {:ok, tool} -> {:ok, tool}
      :error -> {:invalid, %{tool: "plan.error.tool_unavailable"}}
    end
  end

  # Turning Note Reader on is a Pro capability read from the stored tier (R-05). Already on is
  # idempotent and off is always allowed, so a block copied onto Free keeps and sheds its tool.
  defp ensure_tool_allowed(%Plan{user_id: user_id}, block, :note_reader, true) do
    cond do
      :note_reader in block.tools ->
        :ok

      Entitlements.capability?(Entitlements.for_user_id(user_id), :note_reader) ->
        :ok

      true ->
        {:invalid, %{tool: "pro.error.note_reader"}}
    end
  end

  defp ensure_tool_allowed(_plan, _block, _tool, _on), do: :ok

  defp cast_on(on) when is_boolean(on), do: {:ok, on}
  defp cast_on(_), do: {:invalid, %{on: "plan.error.change_invalid"}}

  # Missing and foreign blocks are indistinguishable (FR-019).
  defp fetch_block(%Plan{id: plan_id}, block_id) do
    case Repo.one(
           from(b in Block, where: b.id == ^block_id and b.plan_id == ^plan_id),
           @repo_opts
         ) do
      nil -> :gone
      block -> {:ok, block}
    end
  end

  defp changeset_errors(changeset, field) do
    case Keyword.get(changeset.errors, field) do
      {key, _opts} -> %{field => key}
      nil -> %{field => "plan.error.change_invalid"}
    end
  end

  defp cast_day(day) do
    if Day.valid?(day), do: {:ok, day}, else: {:invalid, %{day: "plan.error.day_invalid"}}
  end

  # Own exercises and visible templates are usable; foreign, hidden and missing ones are
  # indistinguishable (FR-019).
  defp fetch_exercise(%Plan{user_id: user_id}, exercise_id) do
    case Repo.one(
           from(e in Exercise,
             where:
               e.id == ^exercise_id and
                 (e.user_id == ^user_id or (is_nil(e.user_id) and e.listed))
           ),
           @repo_opts
         ) do
      nil -> :gone
      exercise -> {:ok, exercise}
    end
  end

  defp day_count(plan_id, day) do
    Repo.aggregate(
      from(b in Block, where: b.plan_id == ^plan_id and b.day == ^day),
      :count,
      :id,
      @repo_opts
    )
  end

  defp ensure_room(plan_id, day) do
    if day_count(plan_id, day) >= Entitlements.safety(:blocks_per_day),
      do: {:full, day},
      else: :ok
  end

  # A client-chosen block id already used by any row is refused, never overwritten.
  defp ensure_new_block(block_id) do
    if Repo.exists?(from(b in Block, where: b.id == ^block_id), @repo_opts),
      do: :gone,
      else: :ok
  end

  @doc "How many of the user's blocks use `exercise_id` (0 for foreign or malformed ids)."
  def count_blocks_using_exercise(%Scope{user: user}, exercise_id) do
    case Ecto.UUID.cast(exercise_id) do
      {:ok, id} ->
        Repo.aggregate(
          from(b in Block,
            join: p in Plan,
            on: p.id == b.plan_id,
            where: b.exercise_id == ^id and p.user_id == ^user.id
          ),
          :count,
          :id,
          @repo_opts
        )

      :error ->
        0
    end
  end

  defp lock_plan(user_id, plan_id) do
    with {:ok, plan_id} <- Ecto.UUID.cast(plan_id),
         %Plan{} = plan <-
           Repo.one(
             from(p in Plan,
               where: p.id == ^plan_id and p.user_id == ^user_id,
               lock: "FOR UPDATE"
             ),
             @repo_opts
           ) do
      {:ok, plan}
    else
      _ -> :plan_gone
    end
  end

  # An id already in the user's ledger was applied before: acknowledge without reapplying.
  # An id owned by someone else is indistinguishable from a missing resource.
  defp record_change(change_id, user_id) do
    row = %{
      id: change_id,
      user_id: user_id,
      inserted_at: DateTime.utc_now()
    }

    case Repo.insert_all(
           Change,
           [row],
           [on_conflict: :nothing, conflict_target: :id] ++ @repo_opts
         ) do
      {1, _} ->
        :ok

      {0, _} ->
        if Repo.exists?(
             from(c in Change, where: c.id == ^change_id and c.user_id == ^user_id),
             @repo_opts
           ),
           do: {:duplicate, {:ok, %{duplicate: true}}},
           else: :gone
    end
  end

  defp cast_id(value, field) do
    case Ecto.UUID.cast(value) do
      {:ok, uuid} -> {:ok, uuid}
      :error -> {:invalid, %{field => "plan.error.change_invalid"}}
    end
  end

  defp block_view(%Block{} = block, exercise_name, category, team_key) do
    %{
      id: block.id,
      day: block.day,
      position: block.position,
      exercise_id: block.exercise_id,
      exercise_name: exercise_name,
      category: category,
      origin: if(is_nil(team_key), do: "own", else: "template"),
      duration_minutes: block.duration_minutes,
      start_bpm: block.start_bpm,
      target_bpm: block.target_bpm,
      tools: Tool.readable(block.tools),
      notes: block.notes
    }
  end
end
