defmodule Fretmonk.Billing.Payment do
  @moduledoc """
  One verified payment (data-model.md § 4). `(provider, provider_ref)` is unique, so a payment
  confirmed twice is counted once (SC-003); the violation surfaces as a changeset error on
  `:provider_ref`.

  `user_id`, `purchase_id` and `subscription_id` are set on the struct, never cast. `paid_at` is
  the payment company's time. Nothing here holds card data.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing.{Purchase, Subscription}

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "payments" do
    belongs_to :user, User
    belongs_to :purchase, Purchase
    belongs_to :subscription, Subscription
    field :provider, :string
    field :provider_ref, :string
    field :method, Ecto.Enum, values: [:card, :pix]
    field :amount, :integer
    field :currency, Ecto.Enum, values: [:usd, :brl]
    field :paid_at, :utc_datetime
    field :covers_from, :utc_datetime
    field :covers_until, :utc_datetime
    field :confirmation_email_sent_at, :utc_datetime
    field :state, Ecto.Enum, values: [:paid, :refunded, :disputed], default: :paid
    field :plan, Ecto.Enum, values: [:monthly, :yearly]
    # Short form of the card that paid; null for Pix. Never exported
    field :card_brand, :string
    field :card_last4, :string

    timestamps(type: :utc_datetime, updated_at: false)
  end

  @doc "A new payment record."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%__MODULE__{} = payment, attrs) do
    payment
    |> cast(attrs, [
      :provider,
      :provider_ref,
      :method,
      :amount,
      :currency,
      :paid_at,
      :covers_from,
      :covers_until,
      :plan,
      :card_brand,
      :card_last4
    ])
    |> validate_required([
      :provider,
      :provider_ref,
      :method,
      :amount,
      :currency,
      :paid_at,
      :covers_from,
      :covers_until
    ])
    |> validate_number(:amount, greater_than: 0)
    |> validate_format(:card_last4, ~r/\A[0-9]{4}\z/)
    |> validate_covers()
    |> unique_constraint(:provider_ref, name: :payments_provider_ref_index)
  end

  defp validate_covers(changeset) do
    from = get_field(changeset, :covers_from)
    until = get_field(changeset, :covers_until)

    if from && until && DateTime.compare(until, from) != :gt,
      do: add_error(changeset, :covers_until, "must be after covers_from"),
      else: changeset
  end
end
