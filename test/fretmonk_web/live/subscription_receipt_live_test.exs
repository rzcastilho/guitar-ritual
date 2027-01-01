defmodule FretmonkWeb.SubscriptionReceiptLiveTest do
  use FretmonkWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Fretmonk.SubscriptionFixtures

  alias Fretmonk.Billing.Sales

  setup :register_and_sign_in

  setup %{user: user} do
    %{payment: user |> card_account!() |> payment_fixture()}
  end

  test "the owner reads the receipt with every field and the print control", %{
    conn: conn,
    payment: payment
  } do
    {:ok, view, _html} = live(conn, ~p"/account/subscription/receipts/#{payment.id}")

    for id <- ~w(receipt-date receipt-plan receipt-period receipt-amount receipt-method
                 receipt-reference receipt-seller) do
      assert has_element?(view, "#receipt ##{id}")
    end

    assert has_element?(view, "#receipt-method", "4242")
    assert has_element?(view, "#receipt-reference", payment.provider_ref)
    assert has_element?(view, "#receipt-seller", Fretmonk.Entitlements.seller().name)
    assert has_element?(view, "#print-receipt[phx-hook]")
    assert has_element?(view, "#receipt-back[href='/account/subscription']")
    refute has_element?(view, "#receipt-state")
  end

  test "a refunded payment says so", %{conn: conn, payment: payment} do
    payment |> Ecto.Changeset.change(state: :refunded) |> Fretmonk.Repo.update!()

    {:ok, view, _html} = live(conn, ~p"/account/subscription/receipts/#{payment.id}")
    assert has_element?(view, "#receipt-state")
  end

  test "the receipt stays readable with sales closed", %{conn: conn, payment: payment} do
    Sales.put(false, "test")
    assert {:ok, _view, _html} = live(conn, ~p"/account/subscription/receipts/#{payment.id}")
  end

  test "another owner, an unknown id and a malformed id are not found", %{payment: payment} do
    other = Fretmonk.AccountsFixtures.user_fixture()
    other_conn = log_in_user(Phoenix.ConnTest.build_conn(), other)

    assert_error_sent 404, fn ->
      get(other_conn, ~p"/account/subscription/receipts/#{payment.id}")
    end

    assert_error_sent 404, fn ->
      get(other_conn, ~p"/account/subscription/receipts/#{Ecto.UUID.generate()}")
    end

    assert_error_sent 404, fn -> get(other_conn, ~p"/account/subscription/receipts/nope") end
  end
end
