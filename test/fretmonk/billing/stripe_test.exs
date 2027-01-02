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
      refute_received :called
    end
  end

  test "the webhook secret comes from the settings" do
    assert Stripe.webhook_secret() == "whsec_test_fretmonk"
  end
end
