defmodule FretmonkWeb.ProLiveTest do
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Fretmonk.Billing.{ProEntitlement, Sales}
  import Ecto.Query, only: [from: 2]

  alias Fretmonk.{Entitlements, Repo}

  setup :register_and_sign_in

  setup do
    Sales.put(true, "test")
    :ok
  end

  defp form_params(view, extra) do
    view |> element("#pro-form") |> render_change(extra)
  end

  describe "while sales are closed" do
    test "the address is a page that does not exist, even for a visitor", %{conn: conn} do
      Sales.put(false, "test")

      assert_error_sent 404, fn -> get(conn, ~p"/account/pro") end
      assert_error_sent 404, fn -> get(Phoenix.ConnTest.build_conn(), ~p"/account/pro") end
    end

    test "the return address is the 404 for a member and a visitor, before any sign-in redirect",
         %{conn: conn} do
      Sales.put(false, "test")

      assert_error_sent 404, fn -> get(conn, ~p"/account/pro/return") end
      assert_error_sent 404, fn -> get(Phoenix.ConnTest.build_conn(), ~p"/account/pro/return") end

      assert_error_sent 404, fn ->
        get(Phoenix.ConnTest.build_conn(), ~p"/account/pro/return?canceled=1")
      end
    end

    test "a visitor with a choice in the query still gets the 404, not a sign-in redirect" do
      Sales.put(false, "test")

      assert_error_sent 404, fn ->
        get(Phoenix.ConnTest.build_conn(), ~p"/account/pro?plan=yearly&brazil=1&method=pix")
      end
    end
  end

  describe "while sales are open" do
    test "a visitor is sent to sign in and comes back to the same address" do
      conn = Phoenix.ConnTest.build_conn()

      assert {:error, {:redirect, %{to: "/sign-in?" <> query}}} =
               live(conn, ~p"/account/pro?plan=yearly")

      assert URI.decode_query(query)["return_to"] == "/account/pro?plan=yearly"
    end

    test "a visitor's choice round-trips through sign-in and returns selected, age box unticked" do
      path = "/account/pro?plan=yearly&brazil=1&method=pix"

      assert {:error, {:redirect, %{to: "/sign-in?" <> query}}} =
               live(Phoenix.ConnTest.build_conn(), path)

      return_to = URI.decode_query(query)["return_to"]
      assert FretmonkWeb.ReturnTo.sanitize(return_to) == path

      %{conn: conn} = register_and_sign_in(%{conn: Phoenix.ConnTest.build_conn()})
      {:ok, view, _html} = live(conn, return_to)

      assert has_element?(view, "#pro-summary[data-plan=yearly][data-method=pix]")
      assert has_element?(view, "#brazil-choice input[type=checkbox][checked]")
      assert has_element?(view, "#pro-form input[name=age_confirmed]:not([checked])")
      assert Repo.all(Fretmonk.Billing.Purchase) == []
    end

    test "the comparison lists every number and tool of the single source", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")
      comparison = Entitlements.comparison()

      assert has_element?(view, "#pro-comparison")
      assert has_element?(view, "#pro-free-forever")

      for {key, value} <- comparison.free.limits do
        assert has_element?(view, "#pro-free-limit-#{key}")
        assert has_element?(view, "#pro-pro-limit-#{key}")
        assert comparison.pro.limits[key] != nil
        refute is_nil(value)
      end

      assert comparison.pro_tools != []

      for tool <- comparison.pro_tools do
        assert has_element?(view, "#pro-tool-#{tool}")
      end

      assert has_element?(
               view,
               "#pro-free-limit-exercises",
               "#{comparison.free.limits.exercises}"
             )
    end

    @tag identity: %{locale: "en-US"}
    test "offers, no Brazil choice in English, no method choice", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      assert has_element?(view, "#plan-choice")
      assert has_element?(view, "#plan-monthly input[checked]")
      assert has_element?(view, "#plan-yearly", "US$39")
      assert has_element?(view, "#plan-monthly", "US$5")
      assert has_element?(view, "#brazil-choice input[type=checkbox]:not([checked])")
      refute has_element?(view, "#method-choice")
      refute has_element?(view, "#pix-reminder-opt-in")
    end

    test "Brazil is preselected for Portuguese and shows the method choice", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      assert has_element?(view, "#brazil-choice input[type=checkbox][checked]")
      assert has_element?(view, "#method-choice")
      assert has_element?(view, "#pro-summary[data-currency=brl][data-method=card]")
    end

    @tag identity: %{locale: "en-US"}
    test "the summary for yearly in dollars", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro?plan=yearly&brazil=0")

      assert has_element?(view, "#pro-summary[data-amount='3900'][data-currency=usd]")
      assert has_element?(view, "#pro-summary-price", "US$39")
      assert has_element?(view, "#pro-summary-currency", "US dollars")
      assert has_element?(view, "#pro-summary-period", "One year")
      assert has_element?(view, "#pro-summary[data-renews=true]")
      assert has_element?(view, "#pro-summary-next-charge")
      refute has_element?(view, "#pro-summary-ends")
    end

    @tag identity: %{locale: "en-US"}
    test "Brazil with card and with Pix", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro?brazil=1&method=card")
      assert has_element?(view, "#pro-summary[data-currency=brl][data-renews=true]")
      assert has_element?(view, "#method-pix")

      {:ok, view, _html} = live(conn, ~p"/account/pro?brazil=1&method=pix")

      assert has_element?(
               view,
               "#pro-summary[data-currency=brl][data-method=pix][data-renews=false]"
             )

      assert has_element?(view, "#pro-summary-ends")
      refute has_element?(view, "#pro-summary-next-charge")
    end

    test "Pix is ignored without Brazil and unknown values fall back", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro?brazil=0&method=pix&plan=weekly")

      assert has_element?(view, "#pro-summary[data-currency=usd][data-method=card]")
      assert has_element?(view, "#pro-summary[data-plan=monthly]")
    end

    test "the age box gates the continue button and says why", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      assert has_element?(view, "#continue-to-payment[disabled]")
      assert has_element?(view, "#age-required-hint", "18")
      assert has_element?(view, "#age-confirmed:not([checked])")

      form_params(view, %{"age_confirmed" => "true"})
      refute has_element?(view, "#continue-to-payment[disabled]")
      assert has_element?(view, "#age-confirmed[checked]")

      render_change(view, "choose", %{})
      assert has_element?(view, "#continue-to-payment[disabled]")
    end

    test "choices are kept in the URL by patching and the age box is not", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      form_params(view, %{
        "plan" => "yearly",
        "brazil" => "1",
        "method" => "pix",
        "age_confirmed" => "true"
      })

      assert_patch(view, ~p"/account/pro?brazil=1&method=pix&plan=yearly")
      assert has_element?(view, "#pro-summary[data-plan=yearly][data-method=pix]")
      assert has_element?(view, "#age-confirmed[checked]")

      form_params(view, %{"plan" => "monthly", "brazil" => "0", "method" => "pix"})
      assert_patch(view, ~p"/account/pro?brazil=0&method=card&plan=monthly")
      assert has_element?(view, "#pro-summary[data-currency=usd][data-method=card]")
      refute has_element?(view, "#method-choice")
    end

    test "the Pix reminder box is optional, unticked and explains itself", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro?brazil=1&method=pix")

      assert has_element?(view, "#pix-reminder-opt-in:not([checked])")
      refute has_element?(view, "#pix-reminder-opt-in[required]")
      assert has_element?(view, "#pix-reminder-label", "Pix")

      form_params(view, %{"pix_reminder_opt_in" => "true", "age_confirmed" => "true"})
      assert has_element?(view, "#pix-reminder-opt-in[checked]")
      refute has_element?(view, "#continue-to-payment[disabled]")

      form_params(view, %{"method" => "card", "age_confirmed" => "true"})
      refute has_element?(view, "#pix-reminder-opt-in")
    end

    test "terms and privacy links are present", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      assert has_element?(view, "#pro-terms-link[href='/pt-BR/terms']")
      assert has_element?(view, "#pro-privacy-link[href='/pt-BR/privacy']")
    end

    @tag identity: %{locale: "en-US"}
    test "English links go to the English pages", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      assert has_element?(view, "#pro-terms-link[href='/terms']")
      assert has_element?(view, "#pro-privacy-link[href='/privacy']")
    end

    test "continuing without the age box starts nothing and shows the reason", %{
      conn: conn,
      user: user
    } do
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      view |> element("#pro-form") |> render_submit(%{})

      assert has_element?(view, "#age-required-hint.field-error")
      assert Repo.all(Fretmonk.Billing.Purchase) == []
      assert Repo.get(ProEntitlement, user.id) == nil
    end

    test "a page load after sales close is the 404", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")
      Sales.put(false, "test")

      assert_error_sent 404, fn -> live(conn, ~p"/account/pro") end
      assert has_element?(view, "#pro-form")
    end

    test "the live-navigation hook lets an open shop through and redirects a closed one" do
      socket = %Phoenix.LiveView.Socket{}

      assert {:cont, ^socket} = FretmonkWeb.ProLive.on_mount(:sales_open, %{}, %{}, socket)

      Sales.put(false, "test")
      assert {:halt, halted} = FretmonkWeb.ProLive.on_mount(:sales_open, %{}, %{}, socket)
      assert {:redirect, %{to: "/account/pro"}} = halted.redirected
    end
  end

  describe "the trial note" do
    test "a running trial shows when it ends and that the paid period starts today",
         %{conn: conn, user: user} do
      Fretmonk.TrialFixtures.trial_fixture(user, state: :running)

      {:ok, view, _html} = live(conn, ~p"/account/pro")
      assert has_element?(view, "#pro-trial-note")
    end

    test "no note without a running trial", %{conn: conn, user: user} do
      Fretmonk.TrialFixtures.trial_fixture(user, state: :ended)

      {:ok, view, _html} = live(conn, ~p"/account/pro")
      refute has_element?(view, "#pro-trial-note")
    end
  end

  describe "buying by card" do
    import Fretmonk.BillingFixtures

    alias Fretmonk.Billing
    alias Fretmonk.Billing.Purchase
    alias Fretmonk.Billing.SimulatedProvider.Store

    setup %{user: user} do
      on_exit(&Store.reset/0)
      %{user: free!(user)}
    end

    defp continue(view, params \\ %{"age_confirmed" => "true"}),
      do: view |> element("#pro-form") |> render_submit(params)

    test "continue sends the buyer to the company's page and starts one purchase", %{
      conn: conn,
      user: user
    } do
      {:ok, view, _html} = live(conn, ~p"/account/pro?plan=yearly&brazil=0")

      assert {:error, {:redirect, %{to: "/__simulated_payments/checkout/" <> _}}} = continue(view)

      assert [%Purchase{state: :awaiting_payment, plan: :yearly, amount: 3900, user_id: id}] =
               Repo.all(Purchase)

      assert id == user.id
    end

    test "without the age box nothing starts", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      continue(view, %{})
      assert has_element?(view, "#age-required-hint.field-error")
      assert Repo.all(Purchase) == []
    end

    test "the company being down says nothing was charged and starts nothing", %{conn: conn} do
      Store.set_down(true)
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      html = continue(view)
      assert html =~ "Nothing was charged" or html =~ "Nada foi cobrado"
      assert has_element?(view, "#payment-not-started[role=alert]")
      assert has_element?(view, "#continue-to-payment")
      assert Repo.all(Purchase) == []
    end

    test "after the company answers again, the next try starts and the notice is gone", %{
      conn: conn
    } do
      Store.set_down(true)
      {:ok, view, _html} = live(conn, ~p"/account/pro")
      continue(view)
      assert has_element?(view, "#payment-not-started")

      Store.set_down(false)
      assert {:error, {:redirect, _}} = continue(view)
      assert [%Purchase{state: :awaiting_payment}] = Repo.all(Purchase)
    end

    test "a Pix code that cannot be started says nothing was charged and keeps the offers", %{
      conn: conn
    } do
      Store.set_down(true)
      {:ok, view, _html} = live(conn, ~p"/account/pro?plan=monthly&brazil=1&method=pix")

      continue(view)
      assert has_element?(view, "#payment-not-started")
      assert has_element?(view, "#pro-form")
      refute has_element?(view, "#pix-pending")
      assert Repo.all(Purchase) == []
    end

    test "the page says a connection is needed to buy and hides it while connected", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      assert has_element?(view, "#pro-offline[hidden][role=status]")
      assert has_element?(view, "#pro-offline[phx-disconnected]")
      assert has_element?(view, "#pro-offline[phx-connected]")
    end

    test "a payment problem leaves the tier and the practice session alone", %{
      conn: conn,
      user: user
    } do
      Store.set_down(true)
      {:ok, practice, _html} = live(conn, ~p"/practice")
      topic = Billing.topic(user.id)

      # The practice screen reads the tier on its next mount only (Principle I, SC-009).
      refute topic in Registry.keys(Fretmonk.PubSub, practice.pid)

      {:ok, pro, _html} = live(conn, ~p"/account/pro")
      continue(pro)
      assert has_element?(pro, "#payment-not-started")

      Phoenix.PubSub.broadcast(Fretmonk.PubSub, topic, {:tier_changed, :pro})
      _ = :sys.get_state(practice.pid)
      assert Process.alive?(practice.pid)
      assert Repo.get!(Fretmonk.Accounts.User, user.id).tier == :free
    end

    test "an account that became a subscriber meanwhile gets a notice, the plan and no purchase",
         %{conn: conn, user: user} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")
      assert has_element?(view, "#continue-to-payment")

      subscribe!(user)

      continue(view)
      assert has_element?(view, "#flash-info")
      assert has_element?(view, "#current-plan")
      refute has_element?(view, "#continue-to-payment")
      assert Repo.all(from p in Purchase, where: p.state == :awaiting_payment) == []
    end

    test "back before the confirmation shows confirming, then the confirmation", %{
      conn: conn,
      user: user
    } do
      purchase = purchase_fixture(user)
      {:ok, view, _html} = live(conn, ~p"/account/pro/return?purchase=#{purchase.id}")

      assert has_element?(view, "#payment-confirming[role=status]")
      refute has_element?(view, "#pro-form")
      refute has_element?(view, "#continue-to-payment")
      refute has_element?(view, "#payment-confirmation")

      :ok = purchase |> invoice_paid() |> reduced() |> Billing.apply_event()

      assert has_element?(view, "#payment-confirmation[data-plan=monthly][data-currency=usd]")
      assert has_element?(view, "#payment-confirmation-price", "US$5")
      assert has_element?(view, "#payment-confirmation-next")
      refute has_element?(view, "#payment-confirming")
      refute has_element?(view, "#pro-form")
    end

    test "a refusal says so and shows the offers again", %{conn: conn, user: user} do
      purchase = purchase_fixture(user, %{state: :refused})
      {:ok, view, _html} = live(conn, ~p"/account/pro/return?purchase=#{purchase.id}")

      assert has_element?(view, "#payment-refused")
      assert has_element?(view, "#pro-form")
      assert has_element?(view, "#plan-choice")
    end

    test "leaving without paying or an expired purchase shows the offers as before", %{
      conn: conn,
      user: user
    } do
      cancelled = purchase_fixture(user, %{state: :cancelled})
      expired = purchase_fixture(user, %{state: :expired})
      waiting = purchase_fixture(user)

      for path <- [
            ~p"/account/pro/return?purchase=#{cancelled.id}",
            ~p"/account/pro/return?purchase=#{expired.id}",
            ~p"/account/pro/return?purchase=#{waiting.id}&canceled=1"
          ] do
        {:ok, view, _html} = live(conn, path)
        assert has_element?(view, "#pro-form")
        refute has_element?(view, "#payment-confirming")
        refute has_element?(view, "#payment-refused")
        refute has_element?(view, "#payment-confirmation")
      end
    end

    test "another account's purchase behaves as the plans page", %{conn: conn} do
      other = Fretmonk.AccountsFixtures.user_fixture()
      purchase = purchase_fixture(other)
      {:ok, view, _html} = live(conn, ~p"/account/pro/return?purchase=#{purchase.id}")

      assert has_element?(view, "#pro-form")
      refute has_element?(view, "#payment-confirming")
    end

    test "the return address is a page that does not exist while sales are closed", %{
      conn: conn,
      user: user
    } do
      purchase = purchase_fixture(user)
      Sales.put(false, "test")

      assert_error_sent 404, fn -> get(conn, ~p"/account/pro/return?purchase=#{purchase.id}") end
    end
  end

  describe "buying by Pix" do
    import Fretmonk.BillingFixtures

    alias Fretmonk.Billing
    alias Fretmonk.Billing.Purchase
    alias Fretmonk.Billing.SimulatedProvider.Store

    setup %{user: user} do
      on_exit(&Store.reset/0)
      %{user: free!(user)}
    end

    defp continue_pix(view, params),
      do: view |> element("#pro-form") |> render_submit(params)

    defp open_pix(conn, params \\ %{"age_confirmed" => "true"}) do
      {:ok, view, _html} = live(conn, ~p"/account/pro?brazil=1&method=pix")
      continue_pix(view, params)
      view
    end

    test "continue shows the code, copy button, QR with alt text, amount, period and end date", %{
      conn: conn
    } do
      view = open_pix(conn)

      assert [%Purchase{state: :awaiting_payment, method: :pix} = purchase] = Repo.all(Purchase)
      assert has_element?(view, "#pix-pending")
      assert has_element?(view, "#pix-code", purchase.pix_code)
      assert has_element?(view, "#pix-copy")
      assert has_element?(view, ~s|#pix-qr[src="#{purchase.pix_qr_url}"][alt]|)
      assert has_element?(view, "#pix-amount", "R$ 19,90")
      assert has_element?(view, "#pix-period")
      assert has_element?(view, "#pix-ends")
      assert has_element?(view, "#pix-remaining")
      assert has_element?(view, ~s|#pix-pending[phx-hook][data-expires-at]|)
      refute has_element?(view, "#pro-form")
      refute has_element?(view, "#continue-to-payment")
    end

    test "the code is still shown when the page is opened again", %{conn: conn} do
      _view = open_pix(conn)
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      assert has_element?(view, "#pix-pending")
      refute has_element?(view, "#pro-form")
    end

    test "the reminder box is stored only when ticked", %{conn: conn} do
      _view = open_pix(conn, %{"age_confirmed" => "true", "pix_reminder_opt_in" => "true"})
      assert [%Purchase{pix_reminder_opt_in: true}] = Repo.all(Purchase)
    end

    test "without the age box no code is made", %{conn: conn} do
      view = open_pix(conn, %{})

      assert has_element?(view, "#age-required-hint.field-error")
      assert Repo.all(Purchase) == []
    end

    test "a payment with the page open shows the confirmation without a reload", %{conn: conn} do
      view = open_pix(conn)
      [purchase] = Repo.all(Purchase)

      :ok =
        purchase |> pix_succeeded(amount: purchase.amount) |> reduced() |> Billing.apply_event()

      assert has_element?(view, "#payment-confirmation[data-plan=monthly][data-currency=brl]")
      assert has_element?(view, "#payment-confirmation-ends")
      refute has_element?(view, "#pix-pending")
      refute has_element?(view, "#pro-form")
    end

    test "an expired code shows the expiry and a button for a new one", %{conn: conn} do
      view = open_pix(conn)
      [purchase] = Repo.all(Purchase)
      expired_at = DateTime.add(DateTime.utc_now(:second), -1, :second)
      purchase |> Ecto.Changeset.change(expires_at: expired_at) |> Repo.update!()

      assert Billing.expire_pix_codes() == 1

      assert has_element?(view, "#pix-expired")
      assert has_element?(view, "#pix-new-code")
      refute has_element?(view, "#pix-code")
      refute has_element?(view, "#pix-pending")
    end

    test "a payment of the code that expired on the page still shows the confirmation", %{
      conn: conn
    } do
      view = open_pix(conn)
      [purchase] = Repo.all(Purchase)
      past = DateTime.add(DateTime.utc_now(:second), -1, :second)
      purchase |> Ecto.Changeset.change(expires_at: past) |> Repo.update!()
      assert Billing.expire_pix_codes() == 1
      assert has_element?(view, "#pix-expired")

      :ok =
        purchase |> pix_succeeded(amount: purchase.amount) |> reduced() |> Billing.apply_event()

      assert has_element?(view, "#payment-confirmation")
      refute has_element?(view, "#pix-expired")
    end

    test "a new code replaces the expired one", %{conn: conn} do
      view = open_pix(conn)
      [old] = Repo.all(Purchase)
      past = DateTime.add(DateTime.utc_now(:second), -1, :second)
      old |> Ecto.Changeset.change(expires_at: past) |> Repo.update!()
      Billing.expire_pix_codes()

      view |> element("#pix-new-code") |> render_click()

      assert has_element?(view, "#pix-pending")
      refute has_element?(view, "#pix-expired")

      assert [%Purchase{id: new_id, pix_code: code}] =
               Repo.all(from p in Purchase, where: p.state == :awaiting_payment)

      assert new_id != old.id
      assert has_element?(view, "#pix-code", code)
    end

    test "the company being down says nothing was charged and shows no code", %{conn: conn} do
      Store.set_down(true)
      view = open_pix(conn)

      assert has_element?(view, "#payment-not-started")
      refute has_element?(view, "#pix-pending")
      assert Repo.all(Purchase) == []
    end
  end

  describe "the current plan" do
    import Fretmonk.BillingFixtures

    alias Fretmonk.Billing
    alias Fretmonk.Billing.Purchase
    alias Fretmonk.Billing.SimulatedProvider.Store

    setup %{user: user} do
      on_exit(&Store.reset/0)
      %{user: free!(user)}
    end

    test "a card subscriber sees plan, period, price and next charge, and no purchase control",
         %{conn: conn, user: user} do
      next = DateTime.add(DateTime.utc_now(:second), 12, :day)
      subscribe!(user, plan: :yearly, amount: 3900, period_end: next)

      {:ok, view, _html} = live(conn, ~p"/account/pro")

      assert has_element?(view, "#current-plan[data-renews=true][data-plan=yearly]")
      assert has_element?(view, "#current-plan-period")
      assert has_element?(view, "#current-plan-price", "39")
      assert has_element?(view, "#current-plan-next-charge")
      refute has_element?(view, "#current-plan-ends")
      refute has_element?(view, "#continue-to-payment")
      refute has_element?(view, "#pro-form")
      refute has_element?(view, "#pro-comparison")
    end

    test "a Pix buyer with more than 7 days left sees the end date and no purchase control",
         %{conn: conn, user: user} do
      pix_period!(user, DateTime.add(DateTime.utc_now(:second), 20, :day))

      {:ok, view, _html} = live(conn, ~p"/account/pro")

      assert has_element?(view, "#current-plan[data-renews=false]")
      assert has_element?(view, "#current-plan-ends")
      assert has_element?(view, "#current-plan-price")
      refute has_element?(view, "#current-plan-next-charge")
      refute has_element?(view, "#continue-to-payment")
    end

    test "inside the last 7 days of a Pix period the offers are back, starting at its end",
         %{conn: conn, user: user} do
      pix_period!(user, DateTime.add(DateTime.utc_now(:second), 3, :day))

      {:ok, view, _html} = live(conn, ~p"/account/pro")

      refute has_element?(view, "#current-plan")
      assert has_element?(view, "#continue-to-payment")
      assert has_element?(view, "#pro-summary-starts")
    end

    test "after Pro ended the offers are back", %{conn: conn, user: user} do
      pix_period!(user, DateTime.add(DateTime.utc_now(:second), -2, :day))
      user |> Ecto.Changeset.change(tier: :free) |> Repo.update!()

      {:ok, view, _html} = live(conn, ~p"/account/pro")

      refute has_element?(view, "#current-plan")
      assert has_element?(view, "#pro-comparison")
      assert has_element?(view, "#continue-to-payment")
    end

    test "a Free account sees the offers", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      refute has_element?(view, "#current-plan")
      assert has_element?(view, "#continue-to-payment")
    end

    test "an account on Pro without having bought still sees the offers", %{
      conn: conn,
      user: user
    } do
      user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()

      {:ok, view, _html} = live(conn, ~p"/account/pro")

      refute has_element?(view, "#current-plan")
      assert has_element?(view, "#continue-to-payment")
    end

    test "a second tab that pays switches the first to the current plan", %{
      conn: conn,
      user: user
    } do
      {:ok, view, _html} = live(conn, ~p"/account/pro")
      assert has_element?(view, "#continue-to-payment")

      subscribe!(user)
      Phoenix.PubSub.broadcast(Fretmonk.PubSub, Billing.topic(user.id), {:tier_changed, :pro})

      assert has_element?(view, "#current-plan")
      refute has_element?(view, "#continue-to-payment")
    end

    test "the return page right after paying shows the confirmation, not a second plan panel", %{
      conn: conn,
      user: user
    } do
      purchase = purchase_fixture(user, %{state: :paid})
      subscribe!(user)

      {:ok, view, _html} = live(conn, ~p"/account/pro/return?purchase=#{purchase.id}")

      assert has_element?(view, "#payment-confirmation")
      refute has_element?(view, "#current-plan")
      refute has_element?(view, "#continue-to-payment")
    end

    test "a trial account buys and nothing is blocked", %{conn: conn, user: user} do
      user |> Ecto.Changeset.change(tier: :pro) |> Repo.update!()
      {:ok, view, _html} = live(conn, ~p"/account/pro")

      assert {:error, {:redirect, %{to: "/__simulated_payments/checkout/" <> _}}} =
               view |> element("#pro-form") |> render_submit(%{"age_confirmed" => "true"})

      assert [%Purchase{state: :awaiting_payment}] = Repo.all(Purchase)
    end
  end
end
