defmodule GuitarRitual.Gallery.ReadyBlock do
  @moduledoc """
  One block of the week of a ready-made plan (data-model.md § 3). `exercise_id` always points
  at a template row (`user_id IS NULL`); the context enforces it at write time. Written only by
  `GuitarRitual.Gallery`.
  """
  use Ecto.Schema

  alias GuitarRitual.Exercises.Exercise
  alias GuitarRitual.Gallery.ReadyPlan

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "gallery_plan_blocks" do
    belongs_to :gallery_plan, ReadyPlan
    belongs_to :exercise, Exercise
    field :day, :integer
    field :position, :integer
    field :duration_minutes, :integer
    field :start_bpm, :integer
    field :target_bpm, :integer
    field :tools, {:array, :string}, default: []

    timestamps(type: :utc_datetime_usec)
  end
end
