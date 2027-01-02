defmodule Fretmonk.Billing.SubscriptionSwitchProviderDownTest do
  # The simulated company's down switch is global: these tests run alone.
  use Fretmonk.DataCase, async: false

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures, only: [free!: 1]
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Accounts.Scope
  alias Fretmonk.Billing
  alias Fretmonk.Billing.{PlanSwitch, Subscription}
  alias Fretmonk.Billing.SimulatedProvider.Store

  setup do
    user = free!(user_fixture())
    on_exit(fn -> Store.set_down(false) end)
    %{user: user, scope: %Scope{user: user}}
  end

  test "company unavailable: nothing written, nothing sent", %{user: user, scope: scope} do
    sub = card_account!(user)
    Store.set_down(true)

    assert {:error, :provider_unavailable} = Billing.confirm_switch(scope, 3900)

    assert Repo.all(PlanSwitch) == []
    assert Repo.get!(Subscription, sub.id).provider_schedule_ref == nil
    assert events(sub) == []
  end

  test "company unavailable on undo keeps the switch scheduled", %{user: user, scope: scope} do
    card_account!(user)
    {:ok, switch} = Billing.confirm_switch(scope, 3900)
    Store.set_down(true)

    assert {:error, :provider_unavailable} = Billing.undo_switch(scope)
    assert Repo.get!(PlanSwitch, switch.id).state == :scheduled
  end
end
