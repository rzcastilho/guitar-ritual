defmodule FretmonkWeb.SubscriptionLiveSwitchGlobalTest do
  # The configured prices and the simulated company's down switch are global: these run alone.
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Billing.{PlanSwitch, Sales}
  alias Fretmonk.Billing.SimulatedProvider.Store
  alias Fretmonk.Repo

  setup :register_and_sign_in

  setup %{user: user} do
    Sales.put(true, "test")
    card_account!(user, plan: :monthly, amount: 500, currency: :usd)

    config = Application.get_env(:fretmonk, Fretmonk.Entitlements)

    on_exit(fn ->
      Application.put_env(:fretmonk, Fretmonk.Entitlements, config)
      Store.set_down(false)
    end)

    %{config: config}
  end

  test "a price that changed before confirming shows the new summary again", %{
    conn: conn,
    config: config
  } do
    {:ok, view, _html} = live(conn, ~p"/account/subscription")
    view |> element("#switch-plan") |> render_click()
    assert has_element?(view, "#switch-confirm[data-amount='3900']")

    prices = Map.put(Keyword.fetch!(config, :prices), {:usd, :yearly}, 4200)
    Application.put_env(:fretmonk, Fretmonk.Entitlements, Keyword.put(config, :prices, prices))

    view |> element("#confirm-switch") |> render_click()

    assert has_element?(view, "#subscription-result[role=alert]")
    assert has_element?(view, "#switch-confirm[data-amount='4200']")
    assert Repo.all(PlanSwitch) == []

    view |> element("#confirm-switch") |> render_click()
    assert has_element?(view, "#subscription-switch-scheduled")
    assert [%{amount: 4200}] = Repo.all(PlanSwitch)
  end

  test "the company unavailable: reported not done, nothing scheduled", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/account/subscription")
    view |> element("#switch-plan") |> render_click()

    Store.set_down(true)
    view |> element("#confirm-switch") |> render_click()

    assert has_element?(view, "#subscription-result[role=alert]")
    refute has_element?(view, "#subscription-switch-scheduled")
    assert Repo.all(PlanSwitch) == []
  end
end
