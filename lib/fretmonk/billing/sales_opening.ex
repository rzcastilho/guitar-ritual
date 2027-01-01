defmodule Fretmonk.Billing.SalesOpening do
  @moduledoc """
  One row per successful opening, reopening or closing of sales (spec 072, data-model.md § 3).

  Written only by `Fretmonk.Billing.Launch` inside the transaction that changes the switch; no
  product route reads or writes it. A refused or already-open run writes no row (FR-002, FR-003).
  """
  use Ecto.Schema

  @type t :: %__MODULE__{}

  schema "sales_openings" do
    field :kind, Ecto.Enum, values: [:open, :reopen, :close]
    field :at, :utc_datetime
    field :run_by, :string
    field :terms_published_statement, :boolean
    field :test_purchase_statement, :boolean
    field :trials_granted, :integer
    field :trials_resumed, :integer
    field :trials_paused, :integer
    field :announcements_enqueued, :integer
  end
end
