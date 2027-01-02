defmodule Fretmonk.Billing.EventTest do
  use ExUnit.Case, async: true

  alias Fretmonk.Billing.Event

  defp reduce(type, object) do
    assert {:ok, reduced} =
             Event.reduce(%{"id" => "evt_1", "type" => type, "data" => %{"object" => object}})

    reduced
  end

  test "the new types reach the apply job" do
    for type <- ~w(invoice.payment_failed customer.subscription.updated),
        do: assert(type in Event.types())
  end

  describe "invoice.payment_failed" do
    test "keeps the subscription, the invoice, the due instant and the attempt" do
      reduced =
        reduce("invoice.payment_failed", %{
          "id" => "in_9",
          "subscription" => "sub_1",
          "attempt_count" => 2,
          "billing_reason" => "subscription_cycle",
          "customer_email" => "player@example.com",
          "lines" => %{
            "data" => [%{"period" => %{"start" => 1_770_000_000, "end" => 1_772_600_000}}]
          }
        })

      assert reduced == %{
               "event_id" => "evt_1",
               "type" => "invoice.payment_failed",
               "object_id" => "in_9",
               "subscription" => "sub_1",
               "due_at" => 1_770_000_000,
               "attempt" => 2,
               "billing_reason" => "subscription_cycle"
             }
    end

    test "falls back to the invoice's own period start" do
      reduced =
        reduce("invoice.payment_failed", %{"id" => "in_9", "period_start" => 1_770_000_000})

      assert reduced["due_at"] == 1_770_000_000
    end
  end

  describe "customer.subscription.updated" do
    test "keeps the status, the cancel flag, the period end and the schedule" do
      reduced =
        reduce("customer.subscription.updated", %{
          "id" => "sub_1",
          "status" => "active",
          "cancel_at_period_end" => true,
          "current_period_end" => 1_772_600_000,
          "schedule" => "sub_sched_1",
          "default_payment_method" => %{"card" => %{"last4" => "4242"}}
        })

      assert reduced == %{
               "event_id" => "evt_1",
               "type" => "customer.subscription.updated",
               "object_id" => "sub_1",
               "status" => "active",
               "cancel_at_period_end" => true,
               "current_period_end" => 1_772_600_000,
               "schedule_ref" => "sub_sched_1"
             }
    end

    test "reads the period end of the item and a schedule object" do
      reduced =
        reduce("customer.subscription.updated", %{
          "id" => "sub_1",
          "status" => "past_due",
          "items" => %{"data" => [%{"current_period_end" => 1_772_600_000}]},
          "schedule" => %{"id" => "sub_sched_2"}
        })

      assert %{"current_period_end" => 1_772_600_000, "schedule_ref" => "sub_sched_2"} = reduced
      assert reduced["cancel_at_period_end"] == false
    end
  end

  describe "invoice.paid" do
    @paid %{
      "id" => "in_1",
      "subscription" => "sub_1",
      "amount_paid" => 500,
      "currency" => "usd",
      "billing_reason" => "subscription_cycle",
      "lines" => %{"data" => [%{"period" => %{"start" => 1, "end" => 2}}]}
    }

    test "keeps the billing reason and only the short form of the card" do
      reduced =
        reduce(
          "invoice.paid",
          Map.put(@paid, "charge", %{
            "payment_method_details" => %{
              "card" => %{
                "brand" => "Visa",
                "last4" => "4242",
                "exp_month" => 12,
                "fingerprint" => "f"
              }
            }
          })
        )

      assert reduced["billing_reason"] == "subscription_cycle"
      assert reduced["card_brand"] == "visa"
      assert reduced["card_last4"] == "4242"
      refute inspect(reduced) =~ "fingerprint"
      refute inspect(reduced) =~ "exp_month"
    end

    test "a card fact that is not a brand or four digits is dropped" do
      reduced =
        reduce(
          "invoice.paid",
          %{
            @paid
            | "id" => "in_2"
          }
          |> Map.put("payment_method_details", %{
            "card" => %{"brand" => "visa; drop table", "last4" => "4242424242424242"}
          })
        )

      assert reduced["card_brand"] == nil
      assert reduced["card_last4"] == nil
    end

    test "a payment without a card (Pix) has no short form" do
      reduced = reduce("invoice.paid", @paid)
      assert %{"card_brand" => nil, "card_last4" => nil} = reduced
    end
  end

  describe "checkout.session in setup mode" do
    test "completed names the subscription from the metadata and the setup intent" do
      reduced =
        reduce("checkout.session.completed", %{
          "id" => "cs_setup_1",
          "mode" => "setup",
          "setup_intent" => "seti_1",
          "metadata" => %{"subscription_ref" => "sub_1"}
        })

      assert %{
               "object_id" => "cs_setup_1",
               "mode" => "setup",
               "setup_ref" => "seti_1",
               "subscription" => "sub_1",
               "purchase_id" => nil
             } = reduced
    end

    test "expired carries the mode and the subscription" do
      reduced =
        reduce("checkout.session.expired", %{
          "id" => "cs_setup_1",
          "mode" => "setup",
          "metadata" => %{"subscription_ref" => "sub_1"}
        })

      assert %{"object_id" => "cs_setup_1", "mode" => "setup", "subscription" => "sub_1"} =
               reduced
    end

    test "a subscription-mode session keeps its own subscription and purchase" do
      reduced =
        reduce("checkout.session.completed", %{
          "id" => "cs_1",
          "mode" => "subscription",
          "subscription" => "sub_7",
          "payment_status" => "paid",
          "metadata" => %{"purchase_id" => "p1"}
        })

      assert %{"subscription" => "sub_7", "purchase_id" => "p1", "setup_ref" => nil} = reduced
    end
  end

  test "no reduced value carries the raw payload" do
    reduced =
      reduce("invoice.payment_failed", %{
        "id" => "in_9",
        "subscription" => "sub_1",
        "customer_email" => "player@example.com",
        "customer_name" => "Someone"
      })

    refute inspect(reduced) =~ "player@example.com"
    refute inspect(reduced) =~ "Someone"
  end

  test "an unhandled or malformed event is ignored" do
    assert :ignore =
             Event.reduce(%{
               "id" => "e",
               "type" => "customer.created",
               "data" => %{"object" => %{}}
             })

    assert :ignore = Event.reduce(%{"type" => "invoice.paid"})
  end
end
