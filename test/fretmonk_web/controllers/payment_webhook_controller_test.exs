defmodule FretmonkWeb.PaymentWebhookControllerTest do
  use FretmonkWeb.ConnCase, async: true
  use Oban.Testing, repo: Fretmonk.Repo

  import Fretmonk.BillingFixtures

  alias Fretmonk.{Billing, Repo}
  alias Fretmonk.Billing.PaymentEvent
  alias Fretmonk.Billing.Workers.ApplyEvent

  @path "/webhooks/payments/stripe"

  setup do
    user = user_fixture()
    %{purchase: purchase_fixture(user)}
  end

  defp deliver(conn, body, header) do
    conn
    |> put_req_header("content-type", "application/json")
    |> put_req_header("stripe-signature", header)
    |> post(@path, body)
  end

  defp events, do: Repo.all(PaymentEvent)

  test "a valid event answers 200 {} and queues one job with the reduced fields", %{
    conn: conn,
    purchase: purchase
  } do
    event = invoice_paid(purchase, event_id: "evt_ok")
    {body, header} = signed(event)

    conn = deliver(conn, body, header)

    assert json_response(conn, 200) == %{}

    assert [%PaymentEvent{event_id: "evt_ok", type: "invoice.paid", provider: "simulated"}] =
             events()

    assert_enqueued(
      worker: ApplyEvent,
      args: %{"event_id" => "evt_ok", "purchase_id" => purchase.id}
    )
  end

  test "the queued job holds only the reduced fields, no payload", %{
    conn: conn,
    purchase: purchase
  } do
    event =
      purchase
      |> invoice_paid(event_id: "evt_reduced")
      |> put_in(["data", "object", "customer_email"], "buyer@example.com")
      |> put_in(["data", "object", "card"], %{"last4" => "4242"})

    {body, header} = signed(event)
    deliver(conn, body, header)

    [job] = all_enqueued(worker: ApplyEvent)
    refute Map.has_key?(job.args, "data")
    refute inspect(job.args) =~ "buyer@example.com"
    refute inspect(job.args) =~ "4242"
  end

  test "the same event twice is one ledger row and one job", %{conn: conn, purchase: purchase} do
    {body, header} = signed(invoice_paid(purchase, event_id: "evt_twice"))

    assert conn |> deliver(body, header) |> json_response(200) == %{}
    assert build_conn() |> deliver(body, header) |> json_response(200) == %{}

    assert [_one] = events()
    assert [_one] = all_enqueued(worker: ApplyEvent)
  end

  test "a bad signature is 400 with an empty body and one forged issue, nothing stored", %{
    conn: conn,
    purchase: purchase
  } do
    {body, _header} = signed(invoice_paid(purchase, event_id: "evt_forged"))
    {_body, wrong} = signed(%{"x" => 1}, "whsec_other")

    conn = deliver(conn, body, wrong)

    assert response(conn, 400) == ""
    assert [%{kind: :forged, provider_ref: "evt_forged", user_id: nil}] = Billing.list_issues()
    assert events() == []
    refute_enqueued(worker: ApplyEvent)
  end

  test "a missing signature header is 400 with a forged issue", %{conn: conn, purchase: purchase} do
    {body, _header} = signed(invoice_paid(purchase))

    conn =
      conn |> put_req_header("content-type", "application/json") |> post(@path, body)

    assert response(conn, 400) == ""
    assert [%{kind: :forged}] = Billing.list_issues()
  end

  test "a stale timestamp is refused", %{conn: conn, purchase: purchase} do
    body = Jason.encode!(invoice_paid(purchase))
    header = Fretmonk.Billing.Signature.sign(secret(), body, System.os_time(:second) - 1000)

    assert conn |> deliver(body, header) |> response(400) == ""
    assert events() == []
  end

  test "an unhandled event type answers 200 and queues nothing", %{conn: conn} do
    {body, header} =
      signed(%{"id" => "evt_x", "type" => "customer.created", "data" => %{"object" => %{}}})

    assert conn |> deliver(body, header) |> json_response(200) == %{}
    assert events() == []
  end

  test "works while sales are closed (FR-015)", %{conn: conn, purchase: purchase} do
    refute Fretmonk.Billing.Sales.open?()
    {body, header} = signed(invoice_paid(purchase))

    assert conn |> deliver(body, header) |> json_response(200) == %{}
    assert [_job] = all_enqueued(worker: ApplyEvent)
  end
end
