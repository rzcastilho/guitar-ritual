defmodule FretmonkWeb.SimulatedPaymentsControllerTest do
  use FretmonkWeb.ConnCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.AccountsFixtures
  import Fretmonk.BillingFixtures

  alias Fretmonk.Billing
  alias Fretmonk.Repo
  alias Fretmonk.Billing.{Payment, Purchase, Sales, Subscription}
  alias Fretmonk.Billing.SimulatedProvider.Store

  setup do
    Sales.put(true, "test")
    on_exit(&Store.reset/0)
    user = free!(user_fixture())
    scope = %Fretmonk.Accounts.Scope{user: user, session_id: Ecto.UUID.generate()}

    {:ok, %{redirect_url: "/__simulated_payments/checkout/" <> session = url}} =
      Billing.start_purchase(scope, %{
        plan: :monthly,
        currency: :usd,
        method: :card,
        age_confirmed: true
      })

    %{user: user, session: session, url: url, purchase: Repo.one!(Purchase)}
  end

  defp decide(conn, session, action),
    do: post(conn, ~p"/__simulated_payments/checkout/#{session}/decide", %{"action" => action})

  test "the page shows the three decisions", %{conn: conn, url: url} do
    html = conn |> get(url) |> html_response(200)

    assert html =~ ~s(id="sim-pay")
    assert html =~ ~s(id="sim-refuse")
    assert html =~ ~s(id="sim-leave")
  end

  test "an unknown session is a 404", %{conn: conn} do
    assert conn |> get(~p"/__simulated_payments/checkout/nope") |> text_response(404)
  end

  test "paying sends signed confirmations, and applying them makes the account Pro", %{
    conn: conn,
    user: user,
    session: session,
    purchase: purchase
  } do
    conn = decide(conn, session, "pay")
    assert redirected_to(conn) =~ "/account/pro/return?purchase=#{purchase.id}"

    assert %{success: 2} = Oban.drain_queue(queue: :billing)

    assert Repo.reload!(user).tier == :pro
    assert %Purchase{state: :paid} = Repo.reload!(purchase)
    assert [%Payment{amount: 500, currency: :usd}] = Repo.all(Payment)
    assert [%Subscription{state: :active}] = Repo.all(Subscription)
  end

  test "refusing marks the purchase refused and pays nothing", %{
    conn: conn,
    user: user,
    session: session,
    purchase: purchase
  } do
    conn = decide(conn, session, "refuse")
    assert redirected_to(conn) =~ "/account/pro/return?purchase=#{purchase.id}"
    assert %{success: 1} = Oban.drain_queue(queue: :billing)

    assert %Purchase{state: :refused} = Repo.reload!(purchase)
    assert Repo.all(Payment) == []
    assert Repo.reload!(user).tier == :free
  end

  test "leaving sends nothing and goes back flagged as canceled", %{
    conn: conn,
    session: session,
    purchase: purchase
  } do
    conn = decide(conn, session, "leave")
    assert redirected_to(conn) =~ "&canceled=1"
    refute_enqueued(worker: Fretmonk.Billing.Workers.ApplyEvent)
    assert %Purchase{state: :awaiting_payment} = Repo.reload!(purchase)
  end
end
