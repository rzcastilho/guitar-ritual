defmodule GuitarRitual.Plans.Change do
  @moduledoc """
  Idempotency ledger row: a change id the server has already applied (data-model.md § 3).
  """
  use Ecto.Schema

  alias GuitarRitual.Accounts.User

  @primary_key {:id, :binary_id, autogenerate: false}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "plan_changes" do
    belongs_to :user, User
    field :action, :string
    field :result, :map
    field :inserted_at, :utc_datetime_usec
  end
end
