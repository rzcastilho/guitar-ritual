defmodule GuitarRitual.Plans.Block do
  @moduledoc """
  A block of a weekly plan: an exercise placed on a day (data-model.md § 2).

  Only the editable values are cast; `plan_id`, `exercise_id`, `day`, `position` and
  `tools` are set by the context.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias GuitarRitual.Exercises.Exercise
  alias GuitarRitual.Plans.{Plan, Tool}

  @primary_key {:id, :binary_id, autogenerate: false}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "plan_blocks" do
    belongs_to :plan, Plan
    belongs_to :exercise, Exercise
    field :day, :integer
    field :position, :integer
    field :duration_minutes, :integer
    field :start_bpm, :integer
    field :target_bpm, :integer
    field :tools, {:array, Ecto.Enum}, values: Tool.values(), default: []
    field :notes, :string, default: ""

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Validates the editable values (R-10)."
  def values_changeset(%__MODULE__{} = block, attrs) do
    block
    |> cast(attrs, [:duration_minutes], message: fn _, _ -> "exercise.error.duration_invalid" end)
    |> cast(attrs, [:start_bpm, :target_bpm],
      message: fn _, _ -> "exercise.error.tempo_whole_number" end
    )
    |> cast(attrs, [:notes], empty_values: [nil])
    |> update_change(:notes, &(&1 || ""))
    |> validate_inclusion(:duration_minutes, Enum.to_list(5..120//5),
      message: "exercise.error.duration_invalid"
    )
    |> validate_number(:start_bpm,
      greater_than_or_equal_to: 40,
      less_than_or_equal_to: 240,
      message: "exercise.error.tempo_range"
    )
    |> validate_number(:target_bpm,
      greater_than_or_equal_to: 40,
      less_than_or_equal_to: 240,
      message: "exercise.error.tempo_range"
    )
    |> validate_length(:notes,
      max: 2000,
      count: :codepoints,
      message: "plan.error.notes_too_long"
    )
    |> check_constraint(:duration_minutes,
      name: :plan_blocks_duration_valid,
      message: "exercise.error.duration_invalid"
    )
    |> check_constraint(:start_bpm,
      name: :plan_blocks_start_bpm_valid,
      message: "exercise.error.tempo_range"
    )
    |> check_constraint(:target_bpm,
      name: :plan_blocks_target_bpm_valid,
      message: "exercise.error.tempo_range"
    )
    |> check_constraint(:notes,
      name: :plan_blocks_notes_length,
      message: "plan.error.notes_too_long"
    )
    |> check_constraint(:day, name: :plan_blocks_day_range, message: "plan.error.day_invalid")
    |> check_constraint(:position,
      name: :plan_blocks_position_range,
      message: "plan.error.day_full"
    )
    |> check_constraint(:tools,
      name: :plan_blocks_tools_valid,
      message: "plan.error.tool_unavailable"
    )
  end
end
