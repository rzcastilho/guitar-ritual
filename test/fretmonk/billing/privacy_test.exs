defmodule Fretmonk.Billing.PrivacyTest do
  @moduledoc """
  FR-008 / SC-006: no card data, payment body or email address is logged or stored by the payment
  path, and the Pix code and its QR address are gone from every terminal purchase.
  """
  use FretmonkWeb.ConnCase, async: false
  use Oban.Testing, repo: Fretmonk.Repo

  import ExUnit.CaptureLog
  import Fretmonk.BillingFixtures

  alias Fretmonk.{Billing, Repo}
  alias Fretmonk.Billing.{PaymentEvent, PaymentIssue, Purchase}

  @path "/webhooks/payments/stripe"
  @secret_values ["buyer@example.com", "4242424242424242", "4242", "Buyer Name"]

  setup do
    previous = Logger.level()
    Logger.configure(level: :info)
    on_exit(fn -> Logger.configure(level: previous) end)

    %{user: free!(user_fixture())}
  end

  defp pix_purchase(user, state \\ :awaiting_payment) do
    purchase_fixture(user, %{
      method: :pix,
      currency: :brl,
      amount: 1900,
      state: state,
      pix_code: "00020126580014br.gov.bcb.pix0136secret-code",
      pix_qr_url: "https://qr.example/secret.png",
      expires_at: DateTime.add(DateTime.utc_now(:second), -60, :second)
    })
  end

  defp with_personal_data(event) do
    event
    |> put_in(["data", "object", "customer_email"], "buyer@example.com")
    |> put_in(["data", "object", "billing_details"], %{"name" => "Buyer Name"})
    |> put_in(["data", "object", "card"], %{"number" => "4242424242424242", "last4" => "4242"})
  end

  defp deliver(conn, body, header) do
    conn
    |> put_req_header("content-type", "application/json")
    |> put_req_header("stripe-signature", header)
    |> post(@path, body)
  end

  describe "the webhook path" do
    test "logs no body, whether the signature is good or forged", %{conn: conn, user: user} do
      purchase = purchase_fixture(user)
      {body, header} = purchase |> invoice_paid() |> with_personal_data() |> signed()

      log =
        capture_log(fn ->
          assert conn |> deliver(body, header) |> json_response(200) == %{}
          assert build_conn() |> deliver(body, "t=1,v1=forged") |> response(400)
        end)

      for value <- @secret_values, do: refute(log =~ value, "the log holds #{value}")
      refute log =~ body
    end

    test "applying the event logs nothing of the payment either", %{user: user} do
      purchase = pix_purchase(user)

      event =
        purchase |> pix_succeeded(event_id: "evt_private") |> with_personal_data() |> reduced()

      log = capture_log(fn -> Billing.apply_event(event) end)

      for value <- @secret_values, do: refute(log =~ value, "the log holds #{value}")
    end
  end

  describe "storage" do
    test "the ledger and the issue table have no column for a payload, card data or an email" do
      assert Enum.sort(PaymentEvent.__schema__(:fields)) ==
               Enum.sort([:id, :provider, :event_id, :type, :received_at, :processed_at])

      fields = PaymentIssue.__schema__(:fields)
      forbidden = [:payload, :body, :raw, :email, :card, :customer_email, :data, :metadata]
      assert fields -- forbidden == fields
    end

    test "a delivered event leaves a ledger row and no payload, email or card data", %{
      conn: conn,
      user: user
    } do
      purchase = purchase_fixture(user)

      {body, header} =
        purchase |> invoice_paid(event_id: "evt_ledger") |> with_personal_data() |> signed()

      assert conn |> deliver(body, header) |> json_response(200) == %{}

      rows = Repo.all(PaymentEvent)
      assert [%PaymentEvent{event_id: "evt_ledger"}] = rows
      dump = inspect(rows) <> inspect(Repo.all(PaymentIssue)) <> inspect(all_enqueued())
      for value <- @secret_values, do: refute(dump =~ value, "storage holds #{value}")
    end

    test "an issue records ids, an amount and a currency only", %{user: user} do
      purchase = purchase_fixture(user)

      event =
        purchase
        |> invoice_paid(amount: 999)
        |> with_personal_data()
        |> reduced()

      Billing.apply_event(event)

      issues = Repo.all(PaymentIssue)
      assert issues != []
      for value <- @secret_values, do: refute(inspect(issues) =~ value)
    end
  end

  describe "the Pix code" do
    test "is cleared when the code is paid", %{user: user} do
      purchase = pix_purchase(user)
      Billing.apply_event(reduced(pix_succeeded(purchase)))
      assert_cleared(purchase, :paid)
    end

    test "is cleared when the code expires", %{user: user} do
      purchase = pix_purchase(user)
      assert Billing.expire_pix_codes() == 1
      assert_cleared(purchase, :expired)
    end

    test "is cleared when the company refuses or cancels it", %{user: user} do
      refused = pix_purchase(user)
      cancelled = pix_purchase(user)

      Billing.apply_event(reduced(intent_event("payment_intent.payment_failed", refused)))
      Billing.apply_event(reduced(intent_event("payment_intent.canceled", cancelled)))

      assert_cleared(refused, :refused)
      assert_cleared(cancelled, :cancelled)
    end

    test "is cleared when the purchase is voided", %{user: user} do
      purchase = pix_purchase(user)
      assert Billing.void_purchase(purchase.id) == :ok
      assert_cleared(purchase, :voided)
    end

    test "is cleared by every terminal transition of the schema", %{user: user} do
      for state <- [:paid, :expired, :refused, :cancelled, :voided] do
        purchase = pix_purchase(user)
        updated = purchase |> Purchase.transition_changeset(state) |> Repo.update!()
        assert updated.state == state
        assert updated.pix_code == nil
        assert updated.pix_qr_url == nil
      end
    end
  end

  defp assert_cleared(purchase, state) do
    reloaded = Repo.get!(Purchase, purchase.id)
    assert reloaded.state == state
    assert reloaded.pix_code == nil
    assert reloaded.pix_qr_url == nil
  end

  describe "a card change (spec 071, SC-009)" do
    alias Fretmonk.Billing.{Subscription, SubscriptionEvent}
    alias Fretmonk.Billing.SimulatedProvider.Store

    test "only the brand and the last four are stored or logged", %{user: user} do
      Store.reset()
      sub = Fretmonk.SubscriptionFixtures.card_account!(user)
      Store.put_session("cs_setup_private", %{card: %{brand: "visa", last4: "1881"}})

      event =
        Fretmonk.BillingFixtures.event(%{}, "checkout.session.completed", %{
          "id" => "cs_setup_private",
          "mode" => "setup",
          "setup_intent" => "seti_cs_setup_private",
          "customer_email" => "buyer@example.com",
          "payment_method" => %{"card" => %{"number" => "4242424242424242", "last4" => "1881"}},
          "metadata" => %{"subscription_ref" => sub.provider_subscription_ref}
        })

      reduced = reduced(event)
      refute inspect(reduced) =~ "4242424242424242"
      refute inspect(reduced) =~ "buyer@example.com"

      log = capture_log(fn -> Billing.apply_event(reduced) end)
      for value <- @secret_values -- ["4242"], do: refute(log =~ value)

      stored = inspect(Repo.all(SubscriptionEvent)) <> inspect(all_enqueued())
      for value <- ["4242424242424242", "buyer@example.com"], do: refute(stored =~ value)

      assert %{card_brand: "visa", card_last4: "1881"} = Repo.get!(Subscription, sub.id)
    end

    test "the address and the params of the card return carry no card field" do
      fields = Subscription.__schema__(:fields)
      forbidden = [:card_number, :number, :cvc, :cvv, :expiry, :exp_month, :exp_year, :holder]
      assert fields -- forbidden == fields
    end
  end
end
