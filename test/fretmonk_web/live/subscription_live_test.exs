defmodule FretmonkWeb.SubscriptionLiveTest do
  use FretmonkWeb.ConnCase, async: false

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Billing
  alias Fretmonk.Billing.Sales

  setup :register_and_sign_in

  setup do
    Sales.put(true, "test")
    :ok
  end

  describe "access (FR-001)" do
    test "a visitor is sent to sign in" do
      assert {:error, {:redirect, %{to: "/sign-in?" <> _}}} =
               live(Phoenix.ConnTest.build_conn(), ~p"/account/subscription")
    end

    test "never paid with sales open goes to the plans page", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/account/pro"}}} =
               live(conn, ~p"/account/subscription")
    end

    test "never paid with sales closed is the page of an unknown address", %{conn: conn} do
      Sales.put(false, "test")

      assert_error_sent 404, fn -> get(conn, ~p"/account/subscription") end
    end

    test "an account that paid keeps the screen with sales closed", %{conn: conn, user: user} do
      card_account!(user)
      Sales.put(false, "test")

      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      assert has_element?(view, "#subscription-summary")
      refute has_element?(view, "#buy-another-period")
    end
  end

  describe "a card subscriber" do
    setup %{user: user} do
      %{subscription: card_account!(user, plan: :monthly, amount: 500, currency: :usd)}
    end

    test "shows plan, price, method, next charge, payments and terms", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")

      [payment] =
        Billing.subscription_view(%Fretmonk.Accounts.Scope{user: sub_user(sub)}).payments

      assert has_element?(view, "#subscription-summary[data-state=active]")
      assert has_element?(view, "#subscription-method", "4242")
      assert has_element?(view, "#subscription-next-charge")
      refute has_element?(view, "#subscription-ends")
      refute has_element?(view, "#subscription-ended")
      assert has_element?(view, "#payments #payment-#{payment.id}")
      assert has_element?(view, "#receipt-link-#{payment.id}")
      assert has_element?(view, "#subscription-terms a")
    end

    test "a change announced on the account topic is shown without a reload", %{
      conn: conn,
      subscription: sub,
      user: user
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      assert has_element?(view, "#subscription-next-charge")

      cancel_at_period_end!(sub)

      Phoenix.PubSub.broadcast(
        Fretmonk.PubSub,
        Billing.topic(user.id),
        {:subscription_changed, sub.id}
      )

      assert has_element?(view, "#subscription-summary[data-state=cancelled]")
      assert has_element?(view, "#subscription-ends")
      refute has_element?(view, "#subscription-next-charge")
    end
  end

  test "a Pix account sees when Pro ends and can buy another period", %{conn: conn, user: user} do
    pix_account!(user, DateTime.add(DateTime.utc_now(:second), 12, :day))

    {:ok, view, _html} = live(conn, ~p"/account/subscription")

    assert has_element?(view, "#subscription-method", "Pix")
    assert has_element?(view, "#subscription-ends")
    refute has_element?(view, "#subscription-next-charge")
    assert has_element?(view, "#buy-another-period[href='/account/pro']")
  end

  test "an ended account shows the reason and a way back while sales are open", %{
    conn: conn,
    user: user
  } do
    ended_account!(user, :cancelled)

    {:ok, view, _html} = live(conn, ~p"/account/subscription")

    assert has_element?(view, "#subscription-ended[data-reason=cancelled]")
    assert has_element?(view, "#subscription-buy-again[href='/account/pro']")
    refute has_element?(view, "#subscription-next-charge")
  end

  test "the screen writes nothing on mount (FR-017)", %{conn: conn, user: user} do
    sub = card_account!(user)

    {:ok, _view, _html} = live(conn, ~p"/account/subscription")

    assert events(sub) == []
    assert Fretmonk.Repo.reload!(sub) == sub
  end

  describe "cancelling in two presses (FR-005)" do
    setup %{user: user} do
      %{subscription: card_account!(user)}
    end

    test "the first press only opens the confirmation and changes nothing", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      refute has_element?(view, "#cancel-confirm")

      view |> element("#cancel-subscription") |> render_click()

      assert has_element?(view, "#cancel-confirm #confirm-cancel")
      assert has_element?(view, "#cancel-confirm #keep-subscription")
      assert has_element?(view, "#cancel-confirm-last-day")
      assert has_element?(view, "#cancel-confirm-terms")
      assert Fretmonk.Repo.reload!(sub).cancel_effective_at == nil
      assert events(sub) == []
    end

    test "keep closes the confirmation without cancelling", %{conn: conn, subscription: sub} do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      view |> element("#cancel-subscription") |> render_click()
      view |> element("#keep-subscription") |> render_click()

      refute has_element?(view, "#cancel-confirm")
      assert has_element?(view, "#cancel-subscription")
      assert Fretmonk.Repo.reload!(sub).cancel_effective_at == nil
    end

    test "the second press cancels: the screen shows the end date and the undo", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      view |> element("#cancel-subscription") |> render_click()
      view |> element("#confirm-cancel") |> render_click()

      assert has_element?(view, "#subscription-result[role=status]")
      assert has_element?(view, "#subscription-summary[data-state=cancelled]")
      assert has_element?(view, "#subscription-ends")
      assert has_element?(view, "#undo-cancel")
      refute has_element?(view, "#cancel-subscription")
      refute has_element?(view, "#cancel-confirm")
      refute has_element?(view, "#subscription-next-charge")
      assert Fretmonk.Repo.reload!(sub).cancel_effective_at == sub.current_period_end
    end

    test "undo keeps the subscription and the next charge date", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      view |> element("#cancel-subscription") |> render_click()
      view |> element("#confirm-cancel") |> render_click()
      view |> element("#undo-cancel") |> render_click()

      assert has_element?(view, "#subscription-result[role=status]")
      assert has_element?(view, "#subscription-summary[data-state=active]")
      assert has_element?(view, "#subscription-next-charge")
      refute has_element?(view, "#undo-cancel")
      assert Fretmonk.Repo.reload!(sub).current_period_end == sub.current_period_end
    end

    test "a second tab that presses Confirm after the first is told it is already done", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, first, _html} = live(conn, ~p"/account/subscription")
      {:ok, second, _html} = live(conn, ~p"/account/subscription")

      first |> element("#cancel-subscription") |> render_click()
      second |> element("#cancel-subscription") |> render_click()
      first |> element("#confirm-cancel") |> render_click()
      # The second tab already follows the first one's change, so its button is gone; a press
      # that was already on its way (a stale page) arrives as the bare event.
      refute has_element?(second, "#confirm-cancel")
      render_click(second, "confirm_cancel", %{})

      assert has_element?(second, "#subscription-result[role=status]")
      assert has_element?(second, "#subscription-summary[data-state=cancelled]")
      assert [_one] = Enum.filter(events(sub), &(&1.kind == :cancelled))
    end

    test "the other open screen follows the change without a reload", %{conn: conn} do
      {:ok, first, _html} = live(conn, ~p"/account/subscription")
      {:ok, second, _html} = live(conn, ~p"/account/subscription")

      first |> element("#cancel-subscription") |> render_click()
      first |> element("#confirm-cancel") |> render_click()

      assert has_element?(second, "#subscription-summary[data-state=cancelled]")
    end

    test "cancelling is offered with sales closed", %{conn: conn} do
      Sales.put(false, "test")
      {:ok, view, _html} = live(conn, ~p"/account/subscription")

      view |> element("#cancel-subscription") |> render_click()
      view |> element("#confirm-cancel") |> render_click()

      assert has_element?(view, "#subscription-summary[data-state=cancelled]")
    end

    test "a reload after cancelling changes nothing more (FR-017)", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      view |> element("#cancel-subscription") |> render_click()
      view |> element("#confirm-cancel") |> render_click()
      before = events(sub)

      {:ok, reloaded, _html} = live(conn, ~p"/account/subscription")

      assert has_element?(reloaded, "#subscription-summary[data-state=cancelled]")
      assert events(sub) == before
    end
  end

  test "an account with no card subscription is offered no cancellation", %{
    conn: conn,
    user: user
  } do
    pix_account!(user, DateTime.add(DateTime.utc_now(:second), 12, :day))
    {:ok, view, _html} = live(conn, ~p"/account/subscription")

    refute has_element?(view, "#cancel-subscription")
    refute has_element?(view, "#undo-cancel")
  end

  describe "a failed renewal (FR-008, FR-009, FR-011)" do
    setup %{user: user} do
      {subscription, grace} = grace_open_account!(user)
      %{subscription: subscription, grace: grace}
    end

    test "the notice is an alert with the end date and the way to fix it", %{
      conn: conn,
      grace: grace
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")

      assert has_element?(view, "#subscription-summary[data-state=past_due]")
      assert has_element?(view, "#subscription-grace[role=alert]")

      assert has_element?(
               view,
               "#subscription-grace[data-ends-at='#{DateTime.to_iso8601(grace.grace_ends_at)}']"
             )

      assert has_element?(view, "#subscription-grace #change-card")
      refute has_element?(view, "#subscription-next-charge")
    end

    test "switching plan is said to be unavailable during the grace", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")

      assert has_element?(view, "#switch-unavailable")
      refute has_element?(view, "#switch-plan")
    end

    test "the notice appears and disappears with the account's events, without a reload", %{
      conn: conn,
      user: user,
      subscription: subscription,
      grace: grace
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      assert has_element?(view, "#subscription-grace")

      Fretmonk.Repo.update!(
        Ecto.Changeset.change(grace, outcome: :fixed, closed_at: DateTime.utc_now(:second))
      )

      Fretmonk.Repo.update!(Ecto.Changeset.change(subscription, state: :active))

      Phoenix.PubSub.broadcast(
        Fretmonk.PubSub,
        Billing.topic(user.id),
        {:subscription_changed, subscription.id}
      )

      refute has_element?(view, "#subscription-grace")
      assert has_element?(view, "#subscription-summary[data-state=active]")
    end

    test "cancelling during the grace shows Pro until the grace end and no notice", %{
      conn: conn,
      grace: grace
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")

      view |> element("#cancel-subscription") |> render_click()
      view |> element("#confirm-cancel") |> render_click()

      assert has_element?(view, "#subscription-ends")
      assert has_element?(view, "#undo-cancel")
      refute has_element?(view, "#subscription-grace")
      assert Fretmonk.Repo.reload!(grace).outcome == :cancelled
    end
  end

  describe "a renewal that was not fixed" do
    test "the ended reason says which renewal could not be charged", %{conn: conn, user: user} do
      ended_account!(user, :renewal_failed)

      {:ok, view, _html} = live(conn, ~p"/account/subscription")

      assert has_element?(view, "#subscription-ended[data-reason=renewal_failed]")
      refute has_element?(view, "#subscription-grace")
      refute has_element?(view, "#switch-unavailable")
    end

    test "a payment honored after the end reads Pro until the date, not the reason", %{
      conn: conn,
      user: user
    } do
      sub = ended_account!(user, :renewal_failed)
      until = DateTime.add(DateTime.utc_now(:second), 20, :day)

      Fretmonk.Repo.update_all(
        from(e in Fretmonk.Billing.ProEntitlement, where: e.user_id == ^user.id),
        set: [paid_until: until, pro_ended_at: nil, pro_ended_reason: nil]
      )

      Fretmonk.Repo.update_all(from(u in Fretmonk.Accounts.User, where: u.id == ^user.id),
        set: [tier: :pro]
      )

      payment_fixture(sub, %{paid_at: DateTime.utc_now(:second)})

      {:ok, view, _html} = live(conn, ~p"/account/subscription")

      assert has_element?(view, "#subscription-ends")
      assert has_element?(view, "#subscription-ended[data-reason=renewal_failed]")
      refute has_element?(view, "#subscription-grace")
    end
  end

  describe "switching plan (FR-012, FR-013, FR-026)" do
    setup %{user: user} do
      %{subscription: card_account!(user, plan: :monthly, amount: 500, currency: :usd)}
    end

    test "offers the switch and opens the summary with the new plan, full amount and date", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")

      assert has_element?(view, "#switch-plan")
      refute has_element?(view, "#switch-confirm")
      refute has_element?(view, "#switch-unavailable")

      view |> element("#switch-plan") |> render_click()

      assert has_element?(view, "#switch-confirm[data-amount='3900']")
      assert has_element?(view, "#switch-confirm-plan")
      assert has_element?(view, "#switch-confirm-amount", "39")
      assert has_element?(view, "#switch-confirm-nothing-today")
      assert has_element?(view, "#switch-confirm-date")
      assert has_element?(view, "#confirm-switch")
      assert has_element?(view, "#keep-plan")
      # Opening schedules nothing.
      assert Fretmonk.Repo.reload!(sub).provider_schedule_ref == nil
      assert Fretmonk.Repo.all(Fretmonk.Billing.PlanSwitch) == []
    end

    test "keep my plan closes the summary and changes nothing", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      view |> element("#switch-plan") |> render_click()
      view |> element("#keep-plan") |> render_click()

      refute has_element?(view, "#switch-confirm")
      assert has_element?(view, "#switch-plan")
      assert Fretmonk.Repo.all(Fretmonk.Billing.PlanSwitch) == []
    end

    test "the second press schedules it: scheduled panel, undo, no second switch offered", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      view |> element("#switch-plan") |> render_click()
      view |> element("#confirm-switch") |> render_click()

      assert has_element?(view, "#subscription-result[role=status]")
      assert has_element?(view, "#subscription-switch-scheduled[data-plan=yearly]")
      assert has_element?(view, "#subscription-switch-scheduled #undo-switch")
      refute has_element?(view, "#switch-confirm")
      refute has_element?(view, "#switch-plan")
      # Today's plan and price are unchanged.
      assert has_element?(view, "#subscription-summary[data-plan=monthly]")
      assert Fretmonk.Repo.reload!(sub).amount == 500
    end

    test "undo keeps the plan and removes the scheduled panel", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      view |> element("#switch-plan") |> render_click()
      view |> element("#confirm-switch") |> render_click()
      view |> element("#undo-switch") |> render_click()

      assert has_element?(view, "#subscription-result[role=status]")
      refute has_element?(view, "#subscription-switch-scheduled")
      assert has_element?(view, "#switch-plan")
    end

    test "a second tab that presses Confirm after the first is told it is already done", %{
      conn: conn
    } do
      {:ok, first, _html} = live(conn, ~p"/account/subscription")
      {:ok, second, _html} = live(conn, ~p"/account/subscription")
      first |> element("#switch-plan") |> render_click()
      second |> element("#switch-plan") |> render_click()
      first |> element("#confirm-switch") |> render_click()
      # The second tab already follows the first one's change; a press that was already on its way
      # (a stale page) arrives as the bare event.
      refute has_element?(second, "#confirm-switch")
      render_click(second, "confirm_switch", %{"amount" => "3900"})

      assert has_element?(second, "#subscription-result[role=status]")
      assert [_one] = Fretmonk.Repo.all(Fretmonk.Billing.PlanSwitch)
    end

    test "the other open screen follows the change without a reload", %{conn: conn} do
      {:ok, first, _html} = live(conn, ~p"/account/subscription")
      {:ok, second, _html} = live(conn, ~p"/account/subscription")
      first |> element("#switch-plan") |> render_click()
      first |> element("#confirm-switch") |> render_click()

      assert has_element?(second, "#subscription-switch-scheduled")
    end

    test "a yearly subscriber is offered monthly at the monthly price", %{
      conn: conn,
      subscription: sub
    } do
      sub |> Ecto.Changeset.change(plan: :yearly, amount: 3900) |> Fretmonk.Repo.update!()

      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      view |> element("#switch-plan") |> render_click()

      assert has_element?(view, "#switch-confirm[data-amount='500']")
    end

    test "switching is offered with sales closed", %{conn: conn} do
      Sales.put(false, "test")
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      assert has_element?(view, "#switch-plan")
    end
  end

  describe "switching plan is not offered" do
    test "while cancelled: unavailable, with no button", %{conn: conn, user: user} do
      user |> card_account!() |> cancel_at_period_end!()
      {:ok, view, _html} = live(conn, ~p"/account/subscription")

      assert has_element?(view, "#switch-unavailable")
      refute has_element?(view, "#switch-plan")
    end

    test "a Pix payer sees neither the button nor the unavailable note", %{
      conn: conn,
      user: user
    } do
      pix_account!(user, DateTime.add(DateTime.utc_now(:second), 10, :day))
      {:ok, view, _html} = live(conn, ~p"/account/subscription")

      refute has_element?(view, "#switch-plan")
      refute has_element?(view, "#switch-unavailable")
    end

    test "a press that arrives after the subscription was cancelled elsewhere is refused", %{
      conn: conn,
      user: user
    } do
      sub = card_account!(user)
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      # The refresh of the mount is done before the row changes under the open panel.
      render_async(view)
      view |> element("#switch-plan") |> render_click()

      cancel_at_period_end!(sub)
      view |> element("#confirm-switch") |> render_click()

      assert has_element?(view, "#subscription-result[role=alert]")
      assert Fretmonk.Repo.all(Fretmonk.Billing.PlanSwitch) == []
    end
  end

  describe "changing the card (FR-015, FR-016)" do
    setup %{user: user} do
      %{subscription: card_account!(user)}
    end

    defp setup_confirmation(type, sub, session) do
      event =
        Fretmonk.BillingFixtures.event(%{}, type, %{
          "id" => session,
          "mode" => "setup",
          "setup_intent" => "seti_" <> session,
          "metadata" => %{"subscription_ref" => sub.provider_subscription_ref}
        })

      :ok = event |> Fretmonk.BillingFixtures.reduced() |> Billing.apply_event()
    end

    test "the press sends the owner to the company's page and changes nothing", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      assert has_element?(view, "#change-card")

      assert {:error, {:redirect, %{to: "/__simulated_payments/checkout/cs_setup_sim_" <> _}}} =
               view |> element("#change-card") |> render_click()

      assert Fretmonk.Repo.reload!(sub).card_last4 == "4242"
      assert events(sub) == []
    end

    test "is offered while cancelled", %{conn: conn, subscription: sub} do
      cancel_at_period_end!(sub)
      {:ok, view, _html} = live(conn, ~p"/account/subscription")
      assert has_element?(view, "#change-card")
    end

    test "the return shows being confirmed, then changed without a reload", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} =
        live(conn, ~p"/account/subscription/card/return?session_id=cs_setup_ui")

      assert has_element?(view, "#subscription-result[role=status][data-result=card_pending]")
      assert has_element?(view, "#subscription-method", "4242")

      Fretmonk.Billing.SimulatedProvider.Store.put_session("cs_setup_ui", %{
        card: %{brand: "mastercard", last4: "5100"}
      })

      setup_confirmation("checkout.session.completed", sub, "cs_setup_ui")

      assert has_element?(view, "#subscription-result[role=status][data-result=card_changed]")
      assert has_element?(view, "#subscription-method", "5100")
    end

    test "the return after the confirmation already applied shows changed at once", %{
      conn: conn,
      subscription: sub
    } do
      setup_confirmation("checkout.session.completed", sub, "cs_setup_done")

      {:ok, view, _html} =
        live(conn, ~p"/account/subscription/card/return?session_id=cs_setup_done")

      assert has_element?(view, "#subscription-result[data-result=card_changed]")
    end

    test "a refused or expired session says the card was not changed", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription/card/return?session_id=cs_gone")
      assert has_element?(view, "#subscription-result[data-result=card_pending]")

      setup_confirmation("checkout.session.expired", sub, "cs_gone")

      assert has_element?(view, "#subscription-result[data-result=card_not_changed]")
      assert has_element?(view, "#subscription-method", "4242")
    end

    test "leaving the company's page (canceled=1) changes nothing", %{
      conn: conn,
      subscription: sub
    } do
      {:ok, view, _html} = live(conn, ~p"/account/subscription/card/return?canceled=1")

      assert has_element?(view, "#subscription-result[data-result=card_not_changed]")
      assert Fretmonk.Repo.reload!(sub).card_last4 == "4242"
    end

    test "nothing of the card is read from the address", %{conn: conn, subscription: sub} do
      {:ok, _view, html} =
        live(conn, ~p"/account/subscription/card/return?card=4111111111111111&last4=9999")

      refute html =~ "9999"
      assert Fretmonk.Repo.reload!(sub).card_last4 == "4242"
    end
  end

  defp sub_user(sub), do: Fretmonk.Repo.get!(Fretmonk.Accounts.User, sub.user_id)
end
