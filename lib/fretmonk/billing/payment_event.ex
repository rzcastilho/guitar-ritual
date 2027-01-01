defmodule Fretmonk.Billing.PaymentEvent do
  @moduledoc """
  The dedupe ledger of payment confirmations (data-model.md § 6): unique `(provider, event_id)`.
  The payload is never stored (R-14); `processed_at` is set by `ApplyEvent`.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @type t :: %__MODULE__{}

  schema "payment_events" do
    field :provider, :string
    field :event_id, :string
    field :type, :string
    field :received_at, :utc_datetime
    field :processed_at, :utc_datetime
  end

  @doc "A received confirmation; a repeat of `(provider, event_id)` is a changeset error."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%__MODULE__{} = event, attrs) do
    event
    |> cast(attrs, [:provider, :event_id, :type, :received_at, :processed_at])
    |> validate_required([:provider, :event_id, :type, :received_at])
    |> unique_constraint(:event_id, name: :payment_events_provider_event_id_index)
  end
end
