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
    @spec renew(Purchase.t(), DateTime.t(), DateTime.t(), map()) :: [pos_integer()]
    def renew(
          %Purchase{} = purchase,
          %DateTime{} = period_start,
          now \\ DateTime.utc_now(),
          terms \\ %{}
        ) do
      start = DateTime.to_unix(period_start)

      # A scheduled plan switch changes what the company charges from its start (spec 071, FR-012).
      plan = Map.get(terms, :plan, purchase.plan)
      amount = Map.get(terms, :amount, purchase.amount)
      currency = Map.get(terms, :currency, purchase.currency)

      [
        send_event(
          purchase
          |> event_for("invoice.paid", "renewal_#{start}")
          |> put_in(["data", "object"], %{
            "id" => "in_renewal_#{start}_" <> purchase.id,
            "subscription" => subscription_ref(purchase),
            "amount_paid" => amount,
            "currency" => Atom.to_string(currency),
            "lines" => %{
              "data" => [
                %{
                  "period" => %{
                    "start" => start,
                    "end" => period_start |> Period.add(plan) |> DateTime.to_unix()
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

    # The simulated company retries a failed renewal at +1, +3 and +5 days and a last time at
    # +6 days 23 hours: at least three retries, the last one within the final 24 hours of a 7-day
    # grace (spec 071, FR-008, R-05).
    @retry_offsets_s [1, 3, 5] |> Enum.map(&(&1 * 86_400)) |> Kernel.++([6 * 86_400 + 23 * 3_600])

    @doc "The instants, after the due instant, at which the simulated company retries a failed renewal."
    @spec retry_schedule(DateTime.t()) :: [DateTime.t()]
    def retry_schedule(%DateTime{} = due_at),
      do: Enum.map(@retry_offsets_s, &DateTime.add(due_at, &1, :second))

    @doc """
    Sends `invoice.payment_failed` for the renewal due at `due_at`; `attempt` is the company's
    attempt count. The invoice follows the due instant, so attempts of one renewal are one invoice
    and a repeat of an attempt is the same delivery twice.
    """
    @spec payment_failed(Purchase.t(), DateTime.t(), pos_integer()) :: [pos_integer()]
    def payment_failed(%Purchase{} = purchase, %DateTime{} = due_at, attempt \\ 1)
        when is_integer(attempt) and attempt >= 1 do
      start = DateTime.to_unix(due_at)

      [
        send_event(
          purchase
          |> event_for("invoice.payment_failed", "failed_#{start}_#{attempt}")
          |> put_in(["data", "object"], %{
            "id" => invoice_ref(purchase, due_at),
            "subscription" => subscription_ref(purchase),
            "amount_due" => purchase.amount,
            "currency" => Atom.to_string(purchase.currency),
            "attempt_count" => attempt,
            "billing_reason" => "subscription_cycle",
            "lines" => %{
              "data" => [
                %{
                  "period" => %{
                    "start" => start,
                    "end" => due_at |> Period.add(purchase.plan) |> DateTime.to_unix()
                  }
                }
              ]
            },
            "subscription_details" => %{"metadata" => %{"purchase_id" => purchase.id}}
          })
        )
      ]
    end

    @doc "The invoice the simulated company raises for the renewal due at `due_at`."
    @spec invoice_ref(Purchase.t(), DateTime.t()) :: String.t()
    def invoice_ref(%Purchase{id: id}, %DateTime{} = due_at),
      do: "in_renewal_#{DateTime.to_unix(due_at)}_" <> id

    @doc """
    Sends `customer.subscription.updated` with what the company holds now (`status`,
    `cancel_at_period_end`, `current_period_end` as a `DateTime`, `schedule`); the version tags
    the event id, so two updates are two deliveries.
    """
    @spec subscription_updated(Purchase.t(), map(), String.t()) :: [pos_integer()]
    def subscription_updated(%Purchase{} = purchase, attrs, version \\ "1") when is_map(attrs) do
      object =
        %{
          "id" => subscription_ref(purchase),
          "status" => Map.get(attrs, :status, "active"),
          "cancel_at_period_end" => Map.get(attrs, :cancel_at_period_end, false),
          "current_period_end" => unix(Map.get(attrs, :current_period_end)),
          "schedule" => Map.get(attrs, :schedule)
        }

      [
        send_event(
          purchase
          |> event_for("customer.subscription.updated", "updated_#{version}")
          |> put_in(["data", "object"], object)
        )
      ]
    end

    @doc "Sends `customer.subscription.deleted`: the subscription ended at the company."
    @spec subscription_deleted(Purchase.t()) :: [pos_integer()]
    def subscription_deleted(%Purchase{} = purchase) do
      [
        send_event(
          purchase
          |> event_for("customer.subscription.deleted", "deleted")
          |> put_in(["data", "object"], %{"id" => subscription_ref(purchase)})
        )
      ]
    end

    @doc "Sends the completion of a card-change (setup) session that the owner finished."
    @spec setup_completed(Purchase.t(), String.t()) :: [pos_integer()]
    def setup_completed(%Purchase{} = purchase, session_ref) when is_binary(session_ref) do
      [
        send_event(
          purchase
          |> event_for("checkout.session.completed", "setup_done_" <> session_ref)
          |> put_in(["data", "object"], %{
            "id" => session_ref,
            "mode" => "setup",
            "setup_intent" => "seti_" <> session_ref,
            "metadata" => %{"subscription_ref" => subscription_ref(purchase)}
          })
        )
      ]
    end

    @doc "Sends the expiry of a card-change (setup) session the owner abandoned."
    @spec setup_expired(Purchase.t(), String.t()) :: [pos_integer()]
    def setup_expired(%Purchase{} = purchase, session_ref) when is_binary(session_ref) do
      [
        send_event(
          purchase
          |> event_for("checkout.session.expired", "setup_expired_" <> session_ref)
          |> put_in(["data", "object"], %{
            "id" => session_ref,
            "mode" => "setup",
            "metadata" => %{"subscription_ref" => subscription_ref(purchase)}
          })
        )
      ]
    end

    defp unix(%DateTime{} = at), do: DateTime.to_unix(at)
    defp unix(_none), do: nil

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
