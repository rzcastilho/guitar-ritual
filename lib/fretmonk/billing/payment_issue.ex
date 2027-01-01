defmodule Fretmonk.Billing.PaymentIssue do
  @moduledoc """
  A payment the team should look at (data-model.md § 7, FR-027). Holds ids, an amount and a
  currency only: no payload, no card data, no email address.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User

  @kinds [
    :forged,
    :unknown_account,
    :mismatch,
    :duplicate_paid,
    :refund,
    :chargeback,
    :cancel_pending
  ]

  @type t :: %__MODULE__{}

  schema "payment_issues" do
    field :kind, Ecto.Enum, values: @kinds
    belongs_to :user, User, type: :binary_id
    field :provider_ref, :string
    field :amount, :integer
    field :currency, Ecto.Enum, values: [:usd, :brl]

    timestamps(type: :utc_datetime, updated_at: false)
  end

  @doc "The issue kinds."
  def kinds, do: @kinds

  @doc "A new issue; `user_id` is set programmatically, never cast."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%__MODULE__{} = issue, attrs) do
    issue
    |> cast(attrs, [:kind, :provider_ref, :amount, :currency])
    |> validate_required([:kind])
  end
end
