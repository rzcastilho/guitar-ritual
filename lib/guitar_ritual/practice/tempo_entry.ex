defmodule GuitarRitual.Practice.TempoEntry do
  @moduledoc """
  A logged clean tempo (data-model.md § 1). `id` is the client-generated entry id, the
  idempotency key. Soft-deleted rows (`deleted_at`) are tombstones so a late log never
  resurrects a deleted entry (R-02).

  `user_id` comes from the `Scope`, never from the payload.
  """
  use Ecto.Schema

  alias GuitarRitual.Accounts.User
  alias GuitarRitual.Exercises.Exercise

  @primary_key {:id, :binary_id, autogenerate: false}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "practice_tempo_entries" do
    belongs_to :user, User
    belongs_to :exercise, Exercise
    field :exercise_name, :string
    field :bpm, :integer
    field :logged_at, :utc_datetime_usec
    field :deleted_at, :utc_datetime_usec

    timestamps(type: :utc_datetime_usec)
  end
end
