defmodule Fretmonk.Billing.PlanSwitch do
  @moduledoc """
  A scheduled change of billing period (data-model.md § 2). The target price is captured at
  confirmation (FR-026) and applies at `effective_at`, the current period end.

  `subscription_id` is set on the struct, never cast. At most one row per subscription is
  `scheduled` (partial unique index `plan_switches_one_scheduled_index`).
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Billing.Subscription

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @states [:scheduled, :undone, :discarded, :applied]

  @type t :: %__MODULE__{}

  schema "plan_switches" do
    belongs_to :subscription, Subscription
    field :from_plan, Ecto.Enum, values: [:monthly, :yearly]
    field :to_plan, Ecto.Enum, values: [:monthly, :yearly]
    field :currency, Ecto.Enum, values: [:usd, :brl]
    field :amount, :integer
    field :effective_at, :utc_datetime
    field :state, Ecto.Enum, values: @states, default: :scheduled

    timestamps(type: :utc_datetime)
  end

  @doc "The switch states."
  def states, do: @states

  @doc "A new switch; the subscription is on the struct."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%__MODULE__{} = switch, attrs) do
    switch
    |> cast(attrs, [:from_plan, :to_plan, :currency, :amount, :effective_at, :state])
    |> validate_required([:from_plan, :to_plan, :currency, :amount, :effective_at, :state])
    |> validate_number(:amount, greater_than: 0)
    |> validate_distinct_plans()
    |> check_constraint(:to_plan, name: :plan_switches_distinct_plans_check)
    |> unique_constraint(:subscription_id, name: :plan_switches_one_scheduled_index)
  end

  defp validate_distinct_plans(changeset) do
    from = get_field(changeset, :from_plan)
    to = get_field(changeset, :to_plan)

    if from && from == to,
      do: add_error(changeset, :to_plan, "must differ from the current plan"),
      else: changeset
  end
end
