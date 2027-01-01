defmodule Fretmonk.BillingPricesTest do
  # Changes the configured prices, which are global application env: never concurrent with other tests
  use Fretmonk.DataCase, async: false

  import Fretmonk.AccountsFixtures

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{Purchase, Sales}
  alias Fretmonk.Billing.SimulatedProvider.Store

  @now ~U[2027-03-15 10:30:00Z]

  defp scope_for(user), do: %Scope{user: user, session_id: Ecto.UUID.generate()}

  defp choice(plan, currency, method), do: %{plan: plan, currency: currency, method: method}

  defp card_choice(attrs),
    do: Map.merge(%{plan: :yearly, currency: :usd, method: :card, age_confirmed: true}, attrs)

  describe "summary/3" do
    test "an unset price is :price_unset" do
      prices = Application.fetch_env!(:fretmonk, Fretmonk.Entitlements)
      unset = put_in(prices, [:prices, {:brl, :monthly}], nil)
      Application.put_env(:fretmonk, Fretmonk.Entitlements, unset)
      on_exit(fn -> Application.put_env(:fretmonk, Fretmonk.Entitlements, prices) end)

      assert {:error, :price_unset} =
               Billing.summary(choice(:monthly, :brl, :card), scope_for(user_fixture()), @now)
    end
  end

  describe "start_purchase/2 by card" do
    setup do
      Sales.put(true, "test")
      on_exit(&Store.reset/0)
      %{user: Fretmonk.BillingFixtures.free!(user_fixture())}
    end

    test "an unset price starts nothing", %{user: user} do
      prices = Application.fetch_env!(:fretmonk, Fretmonk.Entitlements)
      unset = put_in(prices, [:prices, {:brl, :monthly}], nil)
      Application.put_env(:fretmonk, Fretmonk.Entitlements, unset)
      on_exit(fn -> Application.put_env(:fretmonk, Fretmonk.Entitlements, prices) end)

      assert {:error, :price_unset} =
               Billing.start_purchase(
                 scope_for(user),
                 card_choice(%{plan: :monthly, currency: :brl})
               )

      assert Repo.all(Purchase) == []
    end

    test "the price shown is the one charged even if the configured price moves", %{user: user} do
      assert {:ok, summary} =
               Billing.summary(%{plan: :monthly, currency: :usd, method: :card}, scope_for(user))

      prices = Application.fetch_env!(:fretmonk, Fretmonk.Entitlements)

      Application.put_env(
        :fretmonk,
        Fretmonk.Entitlements,
        put_in(prices, [:prices, {:usd, :monthly}], 900)
      )

      on_exit(fn -> Application.put_env(:fretmonk, Fretmonk.Entitlements, prices) end)

      # the purchase takes the price at the moment it starts, the same `summary/3` rule (FR-004)
      assert {:ok, _} =
               Billing.start_purchase(scope_for(user), card_choice(%{plan: :monthly}))

      assert [%Purchase{amount: 900}] = Repo.all(Purchase)
      assert summary.amount == 500
    end
  end
end
