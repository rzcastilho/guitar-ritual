defmodule GuitarRitual.Practice.CompletedSession do
  @moduledoc """
  A completed session record (data-model.md § 2). Immutable: only an insert changeset
  exists. `id` is the client-generated `session_id`, the idempotency key.

  `user_id` and `plan_id` come from the `Scope`, never from the payload.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias GuitarRitual.Accounts.User
  alias GuitarRitual.Plans.Plan

  @primary_key {:id, :binary_id, autogenerate: false}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "practice_sessions" do
    belongs_to :user, User
    belongs_to :plan, Plan
    field :date, :date
    field :weekday, :integer
    field :minutes, :integer
    field :block_count, :integer

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  @doc "Insert changeset; `id` is set explicitly by the context."
  def insert_changeset(%__MODULE__{} = session, attrs) do
    session
    |> cast(attrs, [:date, :weekday, :minutes, :block_count])
    |> validate_required([:id, :user_id, :date, :weekday, :minutes, :block_count])
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:plan_id)
    |> unique_constraint(:id, name: :practice_sessions_pkey)
    |> check_constraint(:weekday, name: :practice_sessions_weekday_range)
    |> check_constraint(:minutes, name: :practice_sessions_minutes_range)
    |> check_constraint(:block_count, name: :practice_sessions_block_count_range)
  end
end
