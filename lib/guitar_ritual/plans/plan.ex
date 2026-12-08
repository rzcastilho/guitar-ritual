defmodule GuitarRitual.Plans.Plan do
  @moduledoc """
  A user's weekly plan (data-model.md § 1). One per user in this wave.

  Nothing is cast from user input: the owner comes from the `Scope`.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias GuitarRitual.Accounts.User
  alias GuitarRitual.Plans.Block

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "plans" do
    belongs_to :user, User
    field :name, :string
    field :origin, Ecto.Enum, values: [:own], default: :own

    has_many :blocks, Block

    timestamps(type: :utc_datetime_usec)
  end

  @doc "A new plan for `user_id` named `name`."
  def create_changeset(user_id, name) do
    %__MODULE__{user_id: user_id, name: name, origin: :own}
    |> change()
    |> unique_constraint(:user_id, name: :plans_user_id_index)
    |> check_constraint(:name, name: :plans_name_length, message: "plan.error.name_invalid")
    |> check_constraint(:origin, name: :plans_origin_valid, message: "plan.error.origin_invalid")
    |> assoc_constraint(:user)
  end
end
