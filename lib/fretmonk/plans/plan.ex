defmodule Fretmonk.Plans.Plan do
  @moduledoc """
  A user's weekly plan (data-model.md § 1). A user holds several; up to 3 are active at once.

  Nothing is cast from user input: the owner comes from the `Scope`. The `source_*` fields
  (the plan a copy came from) are set only by `copy_changeset/3`.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User
  alias Fretmonk.Plans.Block

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "plans" do
    belongs_to :user, User
    field :name, :string
    field :origin, Ecto.Enum, values: [:own, :gallery, :community], default: :own
    field :source_key, :string
    field :source_title, :string
    field :source_author, :string
    field :active, :boolean, default: false
    field :order_position, :integer

    has_many :blocks, Block

    timestamps(type: :utc_datetime_usec)
  end

  @doc "Casts and validates only the name (create and rename)."
  def name_changeset(plan, attrs) do
    plan
    |> cast(attrs, [:name])
    |> update_change(:name, &trim_name/1)
    |> validate_required(:name, message: "plan.error.name_required")
    |> validate_change(:name, fn :name, name ->
      if String.length(name) > 100, do: [name: {"plan.error.name_too_long", limit: 100}], else: []
    end)
    |> check_constraint(:name, name: :plans_name_length, message: "plan.error.name_invalid")
  end

  # Blank input casts to `nil` over an existing name; `validate_required` then refuses it.
  defp trim_name(nil), do: nil
  defp trim_name(name), do: String.trim(name)

  @doc "A new plan for `user_id` named `name`; `active` is decided by the caller."
  def create_changeset(user_id, name, active) do
    %__MODULE__{user_id: user_id, origin: :own, active: active}
    |> name_changeset(%{name: name})
    |> check_constraint(:origin, name: :plans_origin_valid, message: "plan.error.origin_invalid")
    |> assoc_constraint(:user)
  end

  @doc """
  A new inactive plan for `user_id` copied from a ready-made plan (`kind` `:gallery`) or a
  community publication (`:community`); `source` holds `:source_key`, `:source_title` and
  `:source_author`. The name is validated like `name_changeset/2`.
  """
  def copy_changeset(
        user_id,
        name,
        %{source_key: key, source_title: title, source_author: author},
        kind \\ :gallery
      )
      when kind in [:gallery, :community] do
    %__MODULE__{
      user_id: user_id,
      origin: kind,
      active: false,
      source_key: key,
      source_title: title,
      source_author: author
    }
    |> name_changeset(%{name: name})
    |> check_constraint(:origin, name: :plans_origin_valid, message: "plan.error.origin_invalid")
    |> check_constraint(:source_key,
      name: :plans_source_consistent,
      message: "plan.error.origin_invalid"
    )
    |> assoc_constraint(:user)
  end
end
