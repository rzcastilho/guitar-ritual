defmodule Fretmonk.Billing.SubscriptionEvent do
  @moduledoc """
  The ledger of what happened to a subscription (data-model.md § 4), unique
  `(subscription_id, kind, dedupe_key)` so a repeated press or a repeated company event adds
  nothing (FR-018). `data` holds plain values only (dates, plan, amount, currency, reason),
  never card data. `email_sent_at` is set by `DeliverSubscriptionEmail`.

  `subscription_id` and `user_id` are set on the struct, never cast.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User
  alias Fretmonk.Billing.Subscription
  alias Fretmonk.Repo

  @kinds [
    :cancelled,
    :cancellation_undone,
    :switch_scheduled,
    :switch_undone,
    :switch_discarded,
    :renewal_failed,
    :renewal_fixed,
    :renewal_not_fixed,
    :ended,
    :card_changed,
    :card_change_failed
  ]

  @type t :: %__MODULE__{}
  @type kind ::
          :cancelled
          | :cancellation_undone
          | :switch_scheduled
          | :switch_undone
          | :switch_discarded
          | :renewal_failed
          | :renewal_fixed
          | :renewal_not_fixed
          | :ended
          | :card_changed
          | :card_change_failed

  schema "subscription_events" do
    belongs_to :subscription, Subscription, type: :binary_id
    belongs_to :user, User, type: :binary_id
    field :kind, Ecto.Enum, values: @kinds
    field :dedupe_key, :string
    field :data, :map, default: %{}
    field :email_sent_at, :utc_datetime

    timestamps(type: :utc_datetime, updated_at: false)
  end

  @doc "The event kinds."
  def kinds, do: @kinds

  @doc "A new event; the subscription and the user are on the struct."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%__MODULE__{} = event, attrs) do
    event
    |> cast(attrs, [:kind, :dedupe_key, :data])
    |> validate_required([:kind, :dedupe_key])
    |> unique_constraint(:dedupe_key,
      name: :subscription_events_subscription_id_kind_dedupe_key_index
    )
  end

  @doc """
  Records the event once. `attrs` carries `:subscription_id`, `:user_id`, `:kind`, `:dedupe_key`
  and `:data`. Returns `{:ok, event}` for a new row, `:already` when `(subscription_id, kind,
  dedupe_key)` exists (nothing is written, the transaction stays usable) or `{:error, changeset}`.
  """
  @spec insert_once(map()) :: {:ok, t()} | :already | {:error, Ecto.Changeset.t()}
  def insert_once(attrs) when is_map(attrs) do
    event = %__MODULE__{
      subscription_id: Map.get(attrs, :subscription_id),
      user_id: Map.get(attrs, :user_id)
    }

    changeset = changeset(event, Map.take(attrs, [:kind, :dedupe_key, :data]))

    changeset
    |> Repo.insert(
      on_conflict: :nothing,
      conflict_target: [:subscription_id, :kind, :dedupe_key]
    )
    |> case do
      {:ok, %__MODULE__{id: nil}} -> :already
      other -> other
    end
  end
end
