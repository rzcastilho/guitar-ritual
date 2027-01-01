defmodule Fretmonk.Billing.Sales do
  @moduledoc """
  Whether Pro may be bought (spec 070, R-03; contracts/billing-api.md "Sales").

  Sales are open only when the stored switch is on **and** the product can honour a purchase:
  all four prices are set and cancelling exists in the product. The switch starts closed and no
  product route writes it; `put/2` is for team tooling and tests.
  """
  import Ecto.Query, only: [from: 2]

  alias Fretmonk.{Clock, Entitlements, Repo}
  alias Fretmonk.Billing.SalesState

  @doc "True when the stored switch is on and `openable?/0` holds."
  @spec open?() :: boolean()
  def open?, do: stored_open?() and openable?()

  @doc "True when all four prices are set and cancelling exists in the product."
  @spec openable?() :: boolean()
  def openable?,
    do:
      Entitlements.prices_set?() and
        Application.get_env(:fretmonk, :cancel_in_product, false) == true

  @doc "Turns the stored switch on or off; `changed_by` is free text (`\"mix\"`, `\"test\"`)."
  @spec put(boolean(), String.t()) :: :ok
  def put(open, changed_by) when is_boolean(open) and is_binary(changed_by) do
    Repo.insert!(
      %SalesState{id: 1, open: open, changed_at: Clock.utc_now(), changed_by: changed_by},
      on_conflict: {:replace, [:open, :changed_at, :changed_by]},
      conflict_target: :id
    )

    :ok
  end

  defp stored_open? do
    Repo.one(from s in SalesState, where: s.id == 1, select: s.open) == true
  end
end
