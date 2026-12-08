defmodule GuitarRitual.Practice.DayState do
  @moduledoc """
  The day's session state: one row per user × session date × practiced weekday
  (data-model.md § 1).

  `user_id` and `plan_id` come from the `Scope`, never from the payload.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias GuitarRitual.Accounts.User
  alias GuitarRitual.Plans.Plan

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "practice_day_states" do
    belongs_to :user, User
    belongs_to :plan, Plan
    field :date, :date
    field :weekday, :integer
    field :blocks, :map, default: %{}
    # Not a foreign key: the block may be removed from the plan later (R-11).
    field :focus_block_id, :binary_id
    field :counted_block_ids, {:array, :binary_id}, default: []
    field :saved_at, :utc_datetime_usec

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Validates the snapshot fields; the owner and plan are set by the caller."
  def changeset(%__MODULE__{} = state, attrs) do
    state
    |> cast(attrs, [:date, :weekday, :blocks, :focus_block_id, :saved_at])
    |> validate_required([:date, :weekday, :blocks, :saved_at])
    |> validate_inclusion(:weekday, 1..7)
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:plan_id)
    |> unique_constraint(:date, name: :practice_day_states_user_date_weekday_index)
    |> check_constraint(:weekday, name: :practice_day_states_weekday_range)
    |> check_constraint(:date, name: :practice_day_states_date_floor)
    |> check_constraint(:blocks, name: :practice_day_states_blocks_object)
  end
end
