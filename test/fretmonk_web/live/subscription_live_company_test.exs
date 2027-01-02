defmodule FretmonkWeb.SubscriptionLiveCompanyTest do
  # The company's down switch is global, so this file runs alone.
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Billing.SimulatedProvider.Store

  setup :register_and_sign_in

  setup do
    Store.reset()
    on_exit(&Store.reset/0)
    :ok
  end

  test "an unconfirmed cancellation is reported not done and the screen stays as it was", %{
    conn: conn,
    user: user
  } do
    sub = card_account!(user)
    {:ok, view, _html} = live(conn, ~p"/account/subscription")
    view |> element("#cancel-subscription") |> render_click()

    Store.set_down(true)
    view |> element("#confirm-cancel") |> render_click()

    assert has_element?(view, "#subscription-result[role=alert]")
    assert has_element?(view, "#subscription-summary[data-state=active]")
    assert has_element?(view, "#cancel-subscription")
    assert Fretmonk.Repo.reload!(sub).cancel_effective_at == nil
    assert events(sub) == []
  end

  test "an unconfirmed undo is reported not done and the cancellation stays", %{
    conn: conn,
    user: user
  } do
    user |> card_account!() |> cancel_at_period_end!()
    {:ok, view, _html} = live(conn, ~p"/account/subscription")

    Store.set_down(true)
    view |> element("#undo-cancel") |> render_click()

    assert has_element?(view, "#subscription-result[role=alert]")
    assert has_element?(view, "#subscription-summary[data-state=cancelled]")
  end

  describe "the async refresh (R-07, R-09)" do
    test "a company that answers corrects the screen without marking it last known", %{
      conn: conn,
      user: user
    } do
      sub = card_account!(user)

      Store.put_subscription(sub.provider_subscription_ref, %{
        cancel_at_period_end: true,
        current_period_end: sub.current_period_end
      })

      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      assert render_async(view) =~ "subscription-summary"

      assert has_element?(view, "#subscription-summary[data-state=cancelled]")
      refute has_element?(view, "#subscription-last-known")
    end

    test "the screen renders from the rows, then says the data is last known when down", %{
      conn: conn,
      user: user
    } do
      user |> card_account!() |> cancel_at_period_end!()
      Store.set_down(true)

      {:ok, view, html} = live(conn, ~p"/account/subscription")
      assert html =~ "subscription-summary"

      render_async(view)

      assert has_element?(view, "#subscription-last-known[role=status]")
      assert has_element?(view, "#subscription-summary[data-state=cancelled]")
    end

    test "the static render is from the rows only and is not marked last known", %{
      conn: conn,
      user: user
    } do
      card_account!(user)
      Store.set_down(true)

      html = conn |> get(~p"/account/subscription") |> html_response(200)

      assert html =~ ~s(id="subscription-summary")
      refute html =~ ~s(id="subscription-last-known")
    end

    test "each action the company does not confirm says what it means, as an alert", %{
      conn: conn,
      user: user
    } do
      user |> card_account!()
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      render_async(view)

      Store.set_down(true)

      view |> element("#change-card") |> render_click()
      assert has_element?(view, "#subscription-result[role=alert][data-result=card_not_done]")
      assert has_element?(view, "#subscription-last-known[role=status]")

      view |> element("#cancel-subscription") |> render_click()
      view |> element("#confirm-cancel") |> render_click()
      assert has_element?(view, "#subscription-result[role=alert][data-result=cancel_not_done]")
    end

    test "a switch and its undo the company does not confirm are not done", %{
      conn: conn,
      user: user
    } do
      sub = card_account!(user)
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      render_async(view)

      view |> element("#switch-plan") |> render_click()
      Store.set_down(true)
      view |> element("#confirm-switch") |> render_click()
      assert has_element?(view, "#subscription-result[role=alert][data-result=switch_not_done]")
      assert Fretmonk.Repo.reload!(sub).provider_schedule_ref == nil

      Store.set_down(false)
      view |> element("#switch-plan") |> render_click()
      view |> element("#confirm-switch") |> render_click()
      assert has_element?(view, "#undo-switch")

      Store.set_down(true)
      view |> element("#undo-switch") |> render_click()

      assert has_element?(
               view,
               "#subscription-result[role=alert][data-result=undo_switch_not_done]"
             )

      assert has_element?(view, "#undo-switch")
    end
  end
end
