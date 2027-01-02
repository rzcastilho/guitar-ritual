defmodule Fretmonk.Billing.StripeTest do
  # Some cases change the application environment.
  use ExUnit.Case, async: false

  @moduletag :capture_log

  import ExUnit.CaptureLog

  alias Fretmonk.Billing.{Purchase, Stripe}

  @purchase %Purchase{
    id: "8f0c5a2e-0000-4000-8000-000000000001",
    plan: :monthly,
    method: :card,
    currency: :usd,
    amount: 500,
    provider_session_ref: "cs_test_1",
    provider_payment_ref: "pi_test_1"
  }

  @card_opts %{
    success_url: "https://fretmonk.test/account/pro/return?purchase=p1",
    cancel_url: "https://fretmonk.test/account/pro/return?purchase=p1",
    email: "player@example.com",
    defer_until: nil
  }

  defp read_form(conn) do
    {:ok, body, conn} = Plug.Conn.read_body(conn)
    {URI.decode_query(body), conn}
  end

  defp json(conn, status, body) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(status, Jason.encode!(body))
  end

  describe "start_card_checkout/2" do
    test "creates a subscription Checkout Session and returns its address" do
      test_pid = self()

      Req.Test.stub(Stripe, fn conn ->
        {form, conn} = read_form(conn)
        send(test_pid, {:request, conn.method, conn.request_path, conn.req_headers, form})

        json(conn, 200, %{
          "id" => "cs_test_9",
          "url" => "https://checkout.stripe.test/c/pay/cs_test_9"
        })
      end)

      assert {:ok,
              %{
                session_ref: "cs_test_9",
                redirect_url: "https://checkout.stripe.test/c/pay/cs_test_9"
              }} =
               Stripe.start_card_checkout(@purchase, @card_opts)

      assert_receive {:request, "POST", "/v1/checkout/sessions", headers, form}
      assert {"authorization", "Bearer sk_test_fretmonk"} in headers

      assert {"idempotency-key", "fretmonk-checkout-" <> _} =
               List.keyfind(headers, "idempotency-key", 0)

      assert form["mode"] == "subscription"
      assert form["client_reference_id"] == @purchase.id
      assert form["metadata[purchase_id]"] == @purchase.id
      assert form["subscription_data[metadata][purchase_id]"] == @purchase.id
      assert form["customer_email"] == "player@example.com"
      assert form["success_url"] == @card_opts.success_url
      assert form["cancel_url"] == @card_opts.cancel_url
      assert form["line_items[0][quantity]"] == "1"
      assert form["line_items[0][price_data][currency]"] == "usd"
      assert form["line_items[0][price_data][unit_amount]"] == "500"
      assert form["line_items[0][price_data][recurring][interval]"] == "month"
      refute Map.has_key?(form, "subscription_data[trial_end]")
      refute Map.has_key?(form, "line_items[1][quantity]")
    end

    test "a yearly plan uses the year interval" do
      test_pid = self()

      Req.Test.stub(Stripe, fn conn ->
        {form, conn} = read_form(conn)
        send(test_pid, {:form, form})
        json(conn, 200, %{"id" => "cs_test_9", "url" => "https://checkout.stripe.test/c"})
      end)

      assert {:ok, _} =
               Stripe.start_card_checkout(%{@purchase | plan: :yearly, amount: 3900}, @card_opts)

      assert_receive {:form, form}
      assert form["line_items[0][price_data][recurring][interval]"] == "year"
      assert form["line_items[0][price_data][unit_amount]"] == "3900"
    end

    test "a deferred start sets the trial end and charges the first period now" do
      test_pid = self()
      defer_until = ~U[2027-02-10 12:00:00Z]

      Req.Test.stub(Stripe, fn conn ->
        {form, conn} = read_form(conn)
        send(test_pid, {:form, form})
        json(conn, 200, %{"id" => "cs_test_9", "url" => "https://checkout.stripe.test/c"})
      end)

      assert {:ok, _} =
               Stripe.start_card_checkout(@purchase, %{@card_opts | defer_until: defer_until})

      assert_receive {:form, form}

      assert form["subscription_data[trial_end]"] ==
               Integer.to_string(DateTime.to_unix(defer_until))

      assert form["line_items[1][quantity]"] == "1"
      assert form["line_items[1][price_data][unit_amount]"] == "500"
      refute Map.has_key?(form, "line_items[1][price_data][recurring][interval]")
    end

    test "a company error is :provider_unavailable and logs no body" do
      Req.Test.stub(Stripe, fn conn ->
        json(conn, 500, %{"error" => %{"message" => "secret-detail"}})
      end)

      log =
        capture_log(fn ->
          assert {:error, :provider_unavailable} =
                   Stripe.start_card_checkout(@purchase, @card_opts)
        end)

      refute log =~ "secret-detail"
    end

    test "a transport failure is :provider_unavailable" do
      Req.Test.stub(Stripe, fn conn -> Req.Test.transport_error(conn, :timeout) end)
      assert {:error, :provider_unavailable} = Stripe.start_card_checkout(@purchase, @card_opts)
    end

    test "an answer without a session address is :provider_unavailable" do
      Req.Test.stub(Stripe, fn conn -> json(conn, 200, %{"id" => "cs_test_9"}) end)
      assert {:error, :provider_unavailable} = Stripe.start_card_checkout(@purchase, @card_opts)
    end
  end

  describe "start_pix/2" do
    @pix_purchase %Purchase{@purchase | method: :pix, currency: :brl, amount: 1990}

    test "creates and confirms a Pix PaymentIntent and returns the code" do
      test_pid = self()
      expires = System.os_time(:second) + 1800

      Req.Test.stub(Stripe, fn conn ->
        {form, conn} = read_form(conn)
        send(test_pid, {:request, conn.request_path, form})

        json(conn, 200, %{
          "id" => "pi_test_7",
          "next_action" => %{
            "pix_display_qr_code" => %{
              "data" => "00020126pixcode",
              "image_url_png" => "https://qr.stripe.test/pi_test_7.png",
              "expires_at" => expires
            }
          }
        })
      end)

      assert {:ok,
              %{
                payment_ref: "pi_test_7",
                code: "00020126pixcode",
                qr_url: "https://qr.stripe.test/pi_test_7.png",
                expires_at: expires_at
              }} =
               Stripe.start_pix(@pix_purchase, 1800)

      assert DateTime.to_unix(expires_at) == expires

      assert_receive {:request, "/v1/payment_intents", form}
      assert form["amount"] == "1990"
      assert form["currency"] == "brl"
      assert form["payment_method_types[0]"] == "pix"
      assert form["payment_method_options[pix][expires_after_seconds]"] == "1800"
      assert form["confirm"] == "true"
      assert form["metadata[purchase_id]"] == @pix_purchase.id
    end

    test "an answer without display data is :provider_unavailable" do
      Req.Test.stub(Stripe, fn conn -> json(conn, 200, %{"id" => "pi_test_7"}) end)
      assert {:error, :provider_unavailable} = Stripe.start_pix(@pix_purchase, 1800)
    end

    test "a company error is :provider_unavailable" do
      Req.Test.stub(Stripe, fn conn -> json(conn, 402, %{"error" => %{}}) end)
      assert {:error, :provider_unavailable} = Stripe.start_pix(@pix_purchase, 1800)
    end
  end

  describe "void/1" do
    test "a card purchase expires its Checkout Session" do
      test_pid = self()

      Req.Test.stub(Stripe, fn conn ->
        send(test_pid, {:request, conn.method, conn.request_path})
        json(conn, 200, %{})
      end)

      assert :ok = Stripe.void(@purchase)
      assert_receive {:request, "POST", "/v1/checkout/sessions/cs_test_1/expire"}
    end

    test "a Pix purchase cancels its PaymentIntent" do
      test_pid = self()

      Req.Test.stub(Stripe, fn conn ->
        send(test_pid, {:request, conn.method, conn.request_path})
        json(conn, 200, %{})
      end)

      assert :ok = Stripe.void(%{@purchase | method: :pix})
      assert_receive {:request, "POST", "/v1/payment_intents/pi_test_1/cancel"}
    end

    test "a purchase with no reference is an error and calls nothing" do
      assert {:error, :no_reference} = Stripe.void(%{@purchase | provider_session_ref: nil})
    end

    test "a company error is returned" do
      Req.Test.stub(Stripe, fn conn -> json(conn, 400, %{}) end)
      assert {:error, :provider_unavailable} = Stripe.void(@purchase)
    end
  end

  describe "cancel_subscription/1" do
    test "cancels at once" do
      test_pid = self()

      Req.Test.stub(Stripe, fn conn ->
        send(test_pid, {:request, conn.method, conn.request_path})
        json(conn, 200, %{"status" => "canceled"})
      end)

      assert :ok = Stripe.cancel_subscription("sub_test_1")
      assert_receive {:request, "DELETE", "/v1/subscriptions/sub_test_1"}
    end

    test "a company error is returned" do
      Req.Test.stub(Stripe, fn conn -> json(conn, 404, %{}) end)
      assert {:error, :provider_unavailable} = Stripe.cancel_subscription("sub_test_1")
    end
  end

  describe "subscription management (spec 071)" do
    # Answers by `{method, path}` and tells the test what it received.
    defp route(routes) do
      test_pid = self()

      Req.Test.stub(Stripe, fn conn ->
        {form, conn} = read_form(conn)
        query = URI.decode_query(conn.query_string)
        send(test_pid, {:request, conn.method, conn.request_path, Map.merge(query, form)})

        case Map.fetch(routes, {conn.method, conn.request_path}) do
          {:ok, {status, body}} -> json(conn, status, body)
          :error -> json(conn, 404, %{})
        end
      end)
    end

    test "cancel_at_period_end/1 and resume/1 set the flag on the subscription" do
      route(%{{"POST", "/v1/subscriptions/sub_1"} => {200, %{"id" => "sub_1"}}})

      assert :ok = Stripe.cancel_at_period_end("sub_1")

      assert_receive {:request, "POST", "/v1/subscriptions/sub_1",
                      %{"cancel_at_period_end" => "true"}}

      assert :ok = Stripe.resume("sub_1")

      assert_receive {:request, "POST", "/v1/subscriptions/sub_1",
                      %{"cancel_at_period_end" => "false"}}
    end

    test "a company error or a timeout is :provider_unavailable" do
      route(%{})
      assert {:error, :provider_unavailable} = Stripe.cancel_at_period_end("sub_1")
      assert {:error, :provider_unavailable} = Stripe.resume("sub_1")

      Req.Test.stub(Stripe, fn conn -> Req.Test.transport_error(conn, :timeout) end)
      assert {:error, :provider_unavailable} = Stripe.cancel_at_period_end("sub_1")
    end

    test "schedule_switch/2 creates the price once, then a two-phase schedule without proration" do
      at = ~U[2027-02-01 10:00:00Z]

      route(%{
        {"GET", "/v1/prices"} => {200, %{"data" => []}},
        {"POST", "/v1/prices"} => {200, %{"id" => "price_new"}},
        {"POST", "/v1/subscription_schedules"} =>
          {200,
           %{
             "id" => "sub_sched_1",
             "phases" => [
               %{"start_date" => 1_767_000_000, "items" => [%{"price" => "price_old"}]}
             ]
           }},
        {"POST", "/v1/subscription_schedules/sub_sched_1"} => {200, %{"id" => "sub_sched_1"}}
      })

      assert {:ok, %{schedule_ref: "sub_sched_1"}} =
               Stripe.schedule_switch("sub_1", %{
                 plan: :yearly,
                 currency: :brl,
                 amount: 14_900,
                 effective_at: at
               })

      assert_receive {:request, "GET", "/v1/prices", lookup}
      assert Enum.any?(Map.values(lookup), &(&1 == "fretmonk_brl_yearly_14900"))

      assert_receive {:request, "POST", "/v1/prices", price}
      assert price["unit_amount"] == "14900"
      assert price["currency"] == "brl"
      assert price["recurring[interval]"] == "year"
      assert price["lookup_key"] == "fretmonk_brl_yearly_14900"

      assert_receive {:request, "POST", "/v1/subscription_schedules",
                      %{"from_subscription" => "sub_1"}}

      assert_receive {:request, "POST", "/v1/subscription_schedules/sub_sched_1", phases}
      assert phases["proration_behavior"] == "none"
      assert phases["phases[0][items][0][price]"] == "price_old"
      assert phases["phases[0][end_date]"] == Integer.to_string(DateTime.to_unix(at))
      assert phases["phases[1][items][0][price]"] == "price_new"
    end

    test "schedule_switch/2 reuses a price that already exists" do
      route(%{
        {"GET", "/v1/prices"} => {200, %{"data" => [%{"id" => "price_found"}]}},
        {"POST", "/v1/subscription_schedules"} =>
          {200,
           %{
             "id" => "sub_sched_2",
             "phases" => [%{"start_date" => 1, "items" => [%{"price" => "p"}]}]
           }},
        {"POST", "/v1/subscription_schedules/sub_sched_2"} => {200, %{}}
      })

      assert {:ok, %{schedule_ref: "sub_sched_2"}} =
               Stripe.schedule_switch("sub_1", %{
                 plan: :monthly,
                 currency: :usd,
                 amount: 500,
                 effective_at: ~U[2027-02-01 10:00:00Z]
               })

      refute_received {:request, "POST", "/v1/prices", _}
    end

    test "unschedule_switch/2 releases the schedule" do
      route(%{{"POST", "/v1/subscription_schedules/sub_sched_1/release"} => {200, %{}}})

      assert :ok = Stripe.unschedule_switch("sub_1", "sub_sched_1")
      assert_receive {:request, "POST", "/v1/subscription_schedules/sub_sched_1/release", _}
    end

    test "start_card_change/2 opens a setup-mode Checkout Session for the customer" do
      route(%{
        {"GET", "/v1/subscriptions/sub_1"} => {200, %{"customer" => "cus_1"}},
        {"POST", "/v1/checkout/sessions"} =>
          {200,
           %{"id" => "cs_setup_1", "url" => "https://checkout.stripe.test/c/setup/cs_setup_1"}}
      })

      assert {:ok,
              %{
                session_ref: "cs_setup_1",
                redirect_url: "https://checkout.stripe.test/c/setup/cs_setup_1"
              }} =
               Stripe.start_card_change("sub_1", %{
                 success_url: "https://fretmonk.test/back",
                 cancel_url: "https://fretmonk.test/back?canceled=1"
               })

      assert_receive {:request, "POST", "/v1/checkout/sessions", form}
      assert form["mode"] == "setup"
      assert form["customer"] == "cus_1"
      assert form["success_url"] == "https://fretmonk.test/back"
      assert form["setup_intent_data[metadata][subscription_ref]"] == "sub_1"
      refute Map.has_key?(form, "line_items[0][quantity]")
    end

    test "attach_card/2 sets the default card and returns only brand and last four" do
      route(%{
        {"GET", "/v1/setup_intents/seti_1"} =>
          {200,
           %{
             "payment_method" => %{
               "id" => "pm_1",
               "card" => %{"brand" => "visa", "last4" => "4242", "exp_month" => 1}
             }
           }},
        {"POST", "/v1/subscriptions/sub_1"} => {200, %{}}
      })

      assert {:ok, card} = Stripe.attach_card("sub_1", "seti_1")
      assert card == %{brand: "visa", last4: "4242"}

      assert_receive {:request, "POST", "/v1/subscriptions/sub_1",
                      %{"default_payment_method" => "pm_1"}}
    end

    test "retry_open_invoice/1 pays an invoice, or the latest invoice of a subscription" do
      route(%{
        {"POST", "/v1/invoices/in_1/pay"} => {200, %{}},
        {"GET", "/v1/subscriptions/sub_1"} => {200, %{"latest_invoice" => "in_1"}}
      })

      assert :ok = Stripe.retry_open_invoice("in_1")
      assert_receive {:request, "POST", "/v1/invoices/in_1/pay", _}

      assert :ok = Stripe.retry_open_invoice("sub_1")
      assert_receive {:request, "GET", "/v1/subscriptions/sub_1", _}
      assert_receive {:request, "POST", "/v1/invoices/in_1/pay", _}
    end

    test "fetch_subscription/1 reduces the company's answer" do
      route(%{
        {"GET", "/v1/subscriptions/sub_1"} =>
          {200,
           %{
             "status" => "active",
             "cancel_at_period_end" => true,
             "items" => %{"data" => [%{"current_period_end" => 1_770_000_000}]},
             "schedule" => "sub_sched_1",
             "default_payment_method" => %{"card" => %{"brand" => "visa", "last4" => "4242"}}
           }}
      })

      assert {:ok,
              %{
                status: "active",
                cancel_at_period_end: true,
                current_period_end: ~U[2026-02-02 02:40:00Z],
                schedule_ref: "sub_sched_1",
                card_brand: "visa",
                card_last4: "4242"
              }} = Stripe.fetch_subscription("sub_1")
    end

    test "fetch_subscription/1 with a body it does not understand is unavailable" do
      route(%{{"GET", "/v1/subscriptions/sub_1"} => {200, %{"status" => "active"}}})
      assert {:error, :provider_unavailable} = Stripe.fetch_subscription("sub_1")
    end
  end

  describe "without a secret key" do
    setup do
      previous = Application.get_env(:fretmonk, Stripe)
      Application.put_env(:fretmonk, Stripe, Keyword.delete(previous, :secret_key))
      on_exit(fn -> Application.put_env(:fretmonk, Stripe, previous) end)

      # Any call would reach this stub and fail the test.
      test_pid = self()

      Req.Test.stub(Stripe, fn conn ->
        send(test_pid, :called)
        json(conn, 200, %{})
      end)

      :ok
    end

    test "every start answers :not_configured and calls nothing" do
      assert {:error, :not_configured} = Stripe.start_card_checkout(@purchase, @card_opts)
      assert {:error, :not_configured} = Stripe.start_pix(%{@purchase | method: :pix}, 1800)
      assert {:error, :not_configured} = Stripe.void(@purchase)
      assert {:error, :not_configured} = Stripe.cancel_subscription("sub_1")
      assert {:error, :not_configured} = Stripe.cancel_at_period_end("sub_1")
      assert {:error, :not_configured} = Stripe.resume("sub_1")
      assert {:error, :not_configured} = Stripe.retry_open_invoice("in_1")
      assert {:error, :not_configured} = Stripe.fetch_subscription("sub_1")
      refute_received :called
    end
  end

  test "the webhook secret comes from the settings" do
    assert Stripe.webhook_secret() == "whsec_test_fretmonk"
  end
end
