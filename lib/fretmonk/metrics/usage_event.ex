defmodule Fretmonk.Metrics.UsageEvent do
  @moduledoc """
  One anonymous usage event: account identifier, type and calendar date, nothing else.

  There is no foreign key to `users`: when the account is removed a database trigger replaces
  `account_id` by one random id shared by all the person's events.
  """

  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: false}
  schema "usage_events" do
    field :account_id, :binary_id
    field :type, Ecto.Enum, values: Fretmonk.Metrics.event_types()
    field :date, :date
  end
end
