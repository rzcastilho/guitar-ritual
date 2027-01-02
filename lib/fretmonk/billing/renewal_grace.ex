defmodule Fretmonk.Billing.RenewalGrace do
  @moduledoc """
  The time given to fix a failed renewal (data-model.md § 3): one row per renewal, unique
  `(subscription_id, due_at)`. `grace_ends_at` is `due_at` plus `Entitlements.renewal_grace_days/0`
  calendar days at the same instant of day. `outcome` is `nil` while the grace is open.

  `subscription_id` is set on the struct, never cast.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Billing.Subscription

  @outcomes [:fixed, :expired, :cancelled, :deleted]

  @type t :: %__MODULE__{}

  schema "renewal_graces" do
    belongs_to :subscription, Subscription, type: :binary_id
    field :due_at, :utc_datetime
    field :grace_ends_at, :utc_datetime
    field :attempts, :integer, default: 1
    field :provider_invoice_ref, :string
    field :outcome, Ecto.Enum, values: @outcomes
    field :closed_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @doc "The grace outcomes."
  def outcomes, do: @outcomes

  @doc "A new or updated grace; the subscription is on the struct."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%__MODULE__{} = grace, attrs) do
    grace
    |> cast(attrs, [
      :due_at,
      :grace_ends_at,
      :attempts,
      :provider_invoice_ref,
      :outcome,
      :closed_at
    ])
    |> validate_required([:due_at, :grace_ends_at, :attempts, :provider_invoice_ref])
    |> validate_number(:attempts, greater_than_or_equal_to: 1)
    |> unique_constraint(:due_at, name: :renewal_graces_subscription_id_due_at_index)
  end
end
