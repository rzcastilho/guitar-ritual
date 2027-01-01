# Compiled only with the simulated payments (see `SimulatedProvider`).
if Application.compile_env(:fretmonk, :simulated_payments, false) do
  defmodule Fretmonk.Billing.SimulatedProvider.Webhook do
    @moduledoc """
    What the simulated payment company sends to `POST /webhooks/payments/stripe`: events shaped
    like the real ones (contracts/webhook.md § 2), signed with the simulator's secret and run
    through the real endpoint in the same node, so the signature check, the ledger and the queue
    are the ones of production.
    """
    alias Fretmonk.Billing.{Period, Purchase, Signature, SimulatedProvider}

    # `https`: the release redirects plain requests, and the company always calls over TLS.
    @url "https://localhost/webhooks/payments/stripe"

    @doc """
    Sends the events of a card payment that went through: the session is completed and the first
    invoice is paid. Returns the statuses the webhook answered.
    """
    @spec pay_card(Purchase.t(), DateTime.t()) :: [pos_integer()]
    def pay_card(%Purchase{} = purchase, now \\ DateTime.utc_now()) do
      subscription = subscription_ref(purchase)
      start = purchase.starts_at || now

      [
        event("checkout.session.completed", purchase, %{
          "id" => "cs_done_" <> purchase.id,
          "subscription" => subscription,
          "payment_status" => "paid"
        }),
        event("invoice.paid", purchase, %{
          "id" => "in_" <> purchase.id,
          "subscription" => subscription,
          "amount_paid" => purchase.amount,
          "currency" => Atom.to_string(purchase.currency),
          "lines" => %{
            "data" => [
              %{
                "period" => %{
                  "start" => DateTime.to_unix(start),
                  "end" => start |> Period.add(purchase.plan) |> DateTime.to_unix()
                }
              }
            ]
          },
          "subscription_details" => %{"metadata" => %{"purchase_id" => purchase.id}},
          "status_transitions" => %{"paid_at" => DateTime.to_unix(now)}
        })
      ]
      |> Enum.map(&send_event/1)
    end

    @doc "Sends a refusal: the card was declined."
    @spec refuse(Purchase.t()) :: [pos_integer()]
    def refuse(%Purchase{} = purchase) do
      [
        send_event(
          event("payment_intent.payment_failed", purchase, %{
            "id" => "pi_refused_" <> purchase.id,
            "metadata" => %{"purchase_id" => purchase.id}
          })
        )
      ]
    end

    @doc "Sends the event of a Pix payment that arrived."
    @spec pay_pix(Purchase.t(), DateTime.t()) :: [pos_integer()]
    def pay_pix(%Purchase{} = purchase, now \\ DateTime.utc_now()) do
      [
        send_event(
          event("payment_intent.succeeded", purchase, %{
            "id" => "pi_paid_" <> purchase.id,
            "amount_received" => purchase.amount,
            "currency" => Atom.to_string(purchase.currency),
            "payment_method_types" => ["pix"],
            "metadata" => %{"purchase_id" => purchase.id},
            "created" => DateTime.to_unix(now)
          })
        )
      ]
    end

    @doc """
    Sends the event of the invoice the company raises when the subscription of `purchase` renews,
    for the period that starts at `period_start`. The event id follows the period, so sending it
    again is the same delivery twice.
    """
    @spec renew(Purchase.t(), DateTime.t(), DateTime.t()) :: [pos_integer()]
    def renew(%Purchase{} = purchase, %DateTime{} = period_start, now \\ DateTime.utc_now()) do
      start = DateTime.to_unix(period_start)

      [
        send_event(
          purchase
          |> event_for("invoice.paid", "renewal_#{start}")
          |> put_in(["data", "object"], %{
            "id" => "in_renewal_#{start}_" <> purchase.id,
            "subscription" => subscription_ref(purchase),
            "amount_paid" => purchase.amount,
            "currency" => Atom.to_string(purchase.currency),
            "lines" => %{
              "data" => [
                %{
                  "period" => %{
                    "start" => start,
                    "end" => period_start |> Period.add(purchase.plan) |> DateTime.to_unix()
                  }
                }
              ]
            },
            "subscription_details" => %{"metadata" => %{"purchase_id" => purchase.id}},
            "status_transitions" => %{"paid_at" => DateTime.to_unix(now)}
          })
        )
      ]
    end

    @doc "The reference the company gives the subscription of `purchase`."
    @spec subscription_ref(Purchase.t()) :: String.t()
    def subscription_ref(%Purchase{id: id}), do: "sub_sim_" <> id

    @doc "Sends a paid-looking event signed with a secret that is not the company's; the status."
    @spec forge(Purchase.t()) :: pos_integer()
    def forge(%Purchase{} = purchase) do
      purchase
      |> event_for("checkout.session.completed", "forged")
      |> put_in(["data", "object"], %{
        "id" => "cs_forged_" <> purchase.id,
        "payment_status" => "paid",
        "metadata" => %{"purchase_id" => purchase.id}
      })
      |> send_event("whsec_not_the_companys")
    end

    @doc "Signs `event` and posts it to the webhook through the endpoint; the status it answered."
    @spec send_event(map(), String.t()) :: pos_integer()
    def send_event(event, secret \\ SimulatedProvider.webhook_secret()) do
      body = Jason.encode!(event)
      signature = Signature.sign(secret, body)

      conn =
        :post
        |> Plug.Test.conn(@url, body)
        |> Plug.Conn.put_req_header("content-type", "application/json")
        |> Plug.Conn.put_req_header("stripe-signature", signature)
        |> FretmonkWeb.Endpoint.call(FretmonkWeb.Endpoint.init([]))

      conn.status
    end

    defp event_for(%Purchase{} = purchase, type, tag) do
      %{"id" => "evt_sim_#{tag}_#{purchase.id}", "type" => type, "data" => %{"object" => %{}}}
    end

    defp event(type, %Purchase{} = purchase, object) do
      object = Map.put_new(object, "metadata", %{"purchase_id" => purchase.id})

      %{
        "id" => "evt_sim_" <> type <> "_" <> purchase.id,
        "type" => type,
        "data" => %{"object" => object}
      }
    end
  end
end
