defmodule Fretmonk.Reports.BacklogAlert do
  @moduledoc """
  The single-row armed flag of the unforwarded-report backlog alert (data-model.md § 2).

  `alerted_at` is `nil` while armed and set while an alert is outstanding, so a restart during
  an outage does not alert twice.
  """
  use Ecto.Schema

  @primary_key {:id, :integer, autogenerate: false}

  @type t :: %__MODULE__{}

  schema "report_backlog_alerts" do
    field :alerted_at, :utc_datetime_usec
  end
end
