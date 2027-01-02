defmodule Fretmonk.Billing.Subscription do
  @moduledoc """
  The card subscription created by a first paid invoice (data-model.md § 3).

  `user_id` and `purchase_id` are set on the struct, never cast. At most one row per user is
  `active` or `past_due` (partial unique index `subscriptions_one_live_per_user_index`).
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing.Purchase

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @states [:incomplete, :active, :past_due, :ended]
  @ended_reasons [:cancelled, :renewal_failed, :account_deleted, :duplicate]

  @type t :: %__MODULE__{}
  @type state :: :incomplete | :active | :past_due | :ended

  schema "subscriptions" do
    belongs_to :user, User
    belongs_to :purchase, Purchase
    field :plan, Ecto.Enum, values: [:monthly, :yearly]
    field :currency, Ecto.Enum, values: [:usd, :brl]
    field :amount, :integer
    field :provider_subscription_ref, :string
    field :state, Ecto.Enum, values: @states, default: :incomplete
    field :current_period_end, :utc_datetime
    # Display only, never exported (FR-016); none of the fields below is cast from params
    field :card_brand, :string
    field :card_last4, :string
    field :cancel_requested_at, :utc_datetime
    field :cancel_effective_at, :utc_datetime
    field :ended_at, :utc_datetime
    field :ended_reason, Ecto.Enum, values: @ended_reasons
    field :provider_schedule_ref, :string

    timestamps(type: :utc_datetime)
  end

  @doc "The subscription states."
  def states, do: @states

  @doc "Why a subscription ended (data-model.md subscriptions.ended_reason)."
  def ended_reasons, do: @ended_reasons

  @doc "A new subscription; the owner and the purchase are on the struct."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%__MODULE__{} = subscription, attrs) do
    subscription
    |> cast(attrs, [
      :plan,
      :currency,
      :amount,
      :provider_subscription_ref,
      :state,
      :current_period_end
    ])
    |> validate_required([:plan, :currency, :amount, :provider_subscription_ref, :state])
    |> validate_number(:amount, greater_than: 0)
    |> unique_constraint(:provider_subscription_ref)
    |> unique_constraint(:user_id, name: :subscriptions_one_live_per_user_index)
  end
end
