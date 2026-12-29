defmodule Fretmonk.Reminders.Day do
  @moduledoc """
  The handled day of one account (data-model.md § 2): one row per account and local calendar date,
  whose unique `(user_id, date)` index is the single guard for "one reminder per day".

  A final row (`:sent`, `:skipped`, `:dropped`) is never changed back. Rows are not shown, not
  exported, and deleted after 30 days by `Fretmonk.Reminders.Workers.PruneDays`.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias Fretmonk.Accounts.User

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "reminder_days" do
    belongs_to :user, User
    field :date, :date
    field :status, Ecto.Enum, values: [:sending, :sent, :skipped, :dropped]
    field :due_at, :utc_datetime
    # The Oban job id that owns a `:sending` row (research R-07).
    field :attempt_ref, :integer
    # Committed just before the mailer call; still set on a retry means a crash mid-call.
    field :handover_at, :utc_datetime
    field :provider_message_id, :string
    field :rejected_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  @doc "A new day row for `user_id`; the owner is set on the struct, never cast."
  def changeset(%__MODULE__{} = day, attrs) do
    day
    |> cast(attrs, [
      :date,
      :status,
      :due_at,
      :attempt_ref,
      :handover_at,
      :provider_message_id,
      :rejected_at
    ])
    |> validate_required([:user_id, :date, :status, :due_at])
    |> validate_length(:provider_message_id, max: 128)
    |> foreign_key_constraint(:user_id)
    |> unique_constraint(:date, name: :reminder_days_user_id_date_index)
  end
end
