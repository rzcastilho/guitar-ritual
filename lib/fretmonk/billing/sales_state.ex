defmodule Fretmonk.Billing.SalesState do
  @moduledoc """
  The singleton row that says whether sales are open (data-model.md § 1).

  The migration inserts it closed; no product route writes it. Read through
  `Fretmonk.Billing.Sales`, which also requires the prices and in-product cancelling (R-03).
  """
  use Ecto.Schema

  @primary_key {:id, :integer, autogenerate: false}

  @type t :: %__MODULE__{}

  schema "sales_state" do
    field :open, :boolean, default: false
    field :changed_at, :utc_datetime
    field :changed_by, :string
    field :first_opened_at, :utc_datetime
  end
end
