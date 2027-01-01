defmodule Fretmonk.FreeTierHelpers do
  @moduledoc """
  Shared test helpers of the free-tier limits (feature 068): switch an account's tier and seed
  exercises and plans past a limit, the way an account that was Pro looks after a downgrade.

  The seeders insert rows directly, so they bypass every limit check; they give each row a
  strictly increasing `updated_at` (one second apart, in the past) so "the most recently
  changed" is known. No limit number is written here: counts come from the caller.
  """

  import Ecto.Query, only: [from: 2]

  alias Fretmonk.Accounts.{Scope, User}
  alias Fretmonk.Exercises.{Exercise, NameKey}
  alias Fretmonk.{ExercisesFixtures, Plans, PlansFixtures, TemplateMaterialFixtures}
  alias Fretmonk.Plans.Plan
  alias Fretmonk.Repo

  @doc """
  Sets `users.tier` (`:free` or `:pro`) and returns the scope with the reloaded user, so
  `Entitlements.for_scope/1` sees the new tier. Accepts a scope or a user.
  """
  @spec set_tier(Scope.t() | User.t(), :free | :pro) :: Scope.t() | User.t()
  def set_tier(%Scope{user: user} = scope, tier) do
    %{scope | user: set_tier(user, tier)}
  end

  def set_tier(%User{id: id}, tier) when tier in [:free, :pro] do
    Repo.update_all(from(u in User, where: u.id == ^id), set: [tier: tier])
    Repo.get!(User, id)
  end

  @doc """
  Inserts `count` own exercises named `<prefix> 001`, …; returns them in creation order. The
  first one is the least recently changed, the last one the most recent.

  Options: `:prefix` (default `"Seed"`), `:touch_order` (`:asc`, the default, or `:desc`, which
  makes the first one the most recent).
  """
  @spec seed_exercises(Scope.t() | User.t(), non_neg_integer(), keyword()) :: [Exercise.t()]
  def seed_exercises(owner, count, opts \\ []) do
    user_id = owner_id(owner)
    prefix = Keyword.get(opts, :prefix, "Seed")
    order = Keyword.get(opts, :touch_order, :asc)
    now = DateTime.utc_now()

    for n <- 1..count//1 do
      name = "#{prefix} #{n |> Integer.to_string() |> String.pad_leading(3, "0")}"
      age = if order == :asc, do: count - n + 1, else: n
      stamp = DateTime.add(now, -age, :second)

      Repo.insert!(%Exercise{
        user_id: user_id,
        name: name,
        name_key: NameKey.normalize(name),
        category: :technique,
        default_duration_minutes: 15,
        default_start_bpm: 60,
        default_target_bpm: 120,
        instructions: "",
        inserted_at: stamp,
        updated_at: stamp
      })
    end
  end

  @doc """
  Inserts `count` own plans named `<prefix> 1`, …; returns them in creation order, the first
  being the least recently changed. The first `:active` plans (default 0) are stored-active,
  with `order_position` 1, 2, …

  Options: `:prefix` (default `"Seed plan"`), `:active`.
  """
  @spec seed_plans(Scope.t() | User.t(), non_neg_integer(), keyword()) :: [Plan.t()]
  def seed_plans(owner, count, opts \\ []) do
    user_id = owner_id(owner)
    prefix = Keyword.get(opts, :prefix, "Seed plan")
    active = Keyword.get(opts, :active, 0)
    now = DateTime.utc_now()

    for n <- 1..count//1 do
      stamp = DateTime.add(now, -(count - n + 1), :second)
      active? = n <= active

      Plan.create_changeset(user_id, "#{prefix} #{n}", active?)
      |> Ecto.Changeset.put_change(:inserted_at, stamp)
      |> Ecto.Changeset.put_change(:updated_at, stamp)
      |> Ecto.Changeset.put_change(:order_position, if(active?, do: n))
      |> Repo.insert!()
    end
  end

  @doc """
  Creates the Pro material of feature 069 the way a Pro account would, then puts the account's
  tier back to what it was (so a Free account ends up Free with its Pro material stored):

    * an exercise with 3 audio entries, a CAGED region at position 2 with marks, and 3 tablature
      variations;
    * a plan (the account's active plan, or a new active one) with a block of that exercise whose
      Note Reader is on.

  Returns `%{exercise: ..., plan: ..., block: ...}`. Options: `:name` of the exercise.
  """
  @spec seed_pro_material(Scope.t(), keyword()) :: %{
          exercise: Exercise.t(),
          plan: Plan.t(),
          block: map()
        }
  def seed_pro_material(%Scope{user: %User{id: id} = user} = scope, opts \\ []) do
    previous = Repo.one!(from u in User, where: u.id == ^id, select: u.tier)
    set_tier(user, :pro)

    try do
      fretboard =
        TemplateMaterialFixtures.fretboard_attrs(%{
          "region" => ExercisesFixtures.default_region(%{"kind" => "caged", "position" => 2}),
          "marks" => [
            %{"string" => 6, "fret" => 3, "type" => "root"},
            %{"string" => 5, "fret" => 5, "type" => "note"}
          ]
        })

      attrs =
        ExercisesFixtures.exercise_attrs_with_tablature(
          [
            tablatures:
              for label <- ~w(One Two Three) do
                %{"label" => label, "notes" => [[6, 1, 5, nil]]}
              end
          ],
          Map.take(Map.new(opts), [:name])
        )
        |> Map.put("audio_items", ExercisesFixtures.audio_attrs(3))
        |> Map.put("fretboard", Jason.encode!(fretboard))

      {:ok, exercise, _warnings} = Fretmonk.Exercises.create_exercise(scope, attrs)

      plan = PlansFixtures.plan_fixture(scope, name: "Pro material plan", active: true)
      block = PlansFixtures.block_fixture(scope, plan, exercise)

      {:ok, _} =
        Plans.apply_change(
          scope,
          PlansFixtures.change(
            scope,
            "set_tool",
            %{"block_id" => block.id, "tool" => "note_reader", "on" => true},
            plan
          )
        )

      %{exercise: exercise, plan: plan, block: Map.put(block, :tools, [:note_reader])}
    after
      set_tier(user, previous)
    end
  end

  defp owner_id(%Scope{user: %User{id: id}}), do: id
  defp owner_id(%User{id: id}), do: id
end
