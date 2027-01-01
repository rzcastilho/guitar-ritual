defmodule Fretmonk.Billing.Trial do
  @moduledoc """
  The 14-day Pro trial of an account (spec 072, data-model.md § 2), one row per user.

  The primary key is the account, so a second trial is structurally impossible (FR-010); the row
  goes with the account (`ON DELETE CASCADE`, FR-019). Nothing is cast from params: the grant,
  the pause/resume of a closed sales switch and the sweep write the fields from the server.
  """
  use Ecto.Schema

  alias Fretmonk.Accounts.User

  @primary_key {:user_id, :binary_id, autogenerate: false}
  @foreign_key_type :binary_id

  @type t :: %__MODULE__{}

  schema "trials" do
    belongs_to :user, User, define_field: false
    field :origin, Ecto.Enum, values: [:at_opening, :at_sign_up]
    field :starts_at, :utc_datetime
    field :ends_at, :utc_datetime
    field :state, Ecto.Enum, values: [:running, :paused, :ended, :converted]
    field :remaining_seconds, :integer
    field :converted_at, :utc_datetime
    field :announced_at, :utc_datetime
    field :announcement_email_state, Ecto.Enum, values: [:pending, :sent, :failed]
    field :notice_dismissed_at, :utc_datetime
    field :ending_email_at, :utc_datetime
    field :ending_email_state, Ecto.Enum, values: [:pending, :sent, :failed]

    timestamps(type: :utc_datetime)
  end
end
