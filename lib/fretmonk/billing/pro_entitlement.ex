defmodule Fretmonk.Billing.ProEntitlement do
  @moduledoc """
  The Pro period of an account that ever paid (data-model.md § 5), one row per user.

  Every apply locks the row `FOR UPDATE` (R-05). `paid_until` is the latest end of the applied
  payments (R-06). The reminder fields only drive Pix reminders and never change Pro.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User

  @primary_key {:user_id, :binary_id, autogenerate: false}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "pro_entitlements" do
    belongs_to :user, User, define_field: false
    field :paid_until, :utc_datetime
    field :source, Ecto.Enum, values: [:card, :pix]
    field :pix_reminder_for, :utc_datetime
    field :pix_reminders_on_at, :utc_datetime
    field :pix_reminders_off_at, :utc_datetime
    field :reminder_off_token_hash, :binary
    field :pro_ended_at, :utc_datetime
    field :pro_ended_reason, Ecto.Enum, values: [:cancelled, :renewal_failed, :pix_ended]

    timestamps(type: :utc_datetime)
  end

  @doc "The period written by an applied payment; the row's `user_id` is on the struct."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(%__MODULE__{} = entitlement, attrs) do
    entitlement
    |> cast(attrs, [
      :paid_until,
      :source,
      :pix_reminder_for,
      :pix_reminders_on_at,
      :pix_reminders_off_at,
      :reminder_off_token_hash,
      :pro_ended_at,
      :pro_ended_reason
    ])
    |> validate_required([:paid_until, :source])
    |> unique_constraint(:reminder_off_token_hash,
      name: :pro_entitlements_reminder_off_token_hash_index
    )
  end
end
