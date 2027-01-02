defmodule Fretmonk.Billing.SalesTest do
  # Changes the application environment, so it cannot run beside other tests.
  use Fretmonk.DataCase, async: false

  alias Fretmonk.Billing.{Sales, SalesState}
  alias Fretmonk.{Entitlements, Repo}

  setup do
    prices = Application.get_env(:fretmonk, Entitlements)
    cancel = Application.get_env(:fretmonk, :cancel_in_product)

    on_exit(fn ->
      Application.put_env(:fretmonk, Entitlements, prices)
      Application.put_env(:fretmonk, :cancel_in_product, cancel)
    end)

    :ok
  end

  test "cancel_in_product?/0 is the one reader of the capability" do
    assert Fretmonk.Billing.cancel_in_product?()

    Application.put_env(:fretmonk, :cancel_in_product, false)
    refute Fretmonk.Billing.cancel_in_product?()
    refute Sales.openable?()

    Application.delete_env(:fretmonk, :cancel_in_product)
    refute Fretmonk.Billing.cancel_in_product?()

    Application.put_env(:fretmonk, :cancel_in_product, "yes")
    refute Fretmonk.Billing.cancel_in_product?()
  end

  test "the migration leaves sales closed" do
    assert %SalesState{id: 1, open: false} = Repo.get!(SalesState, 1)
    refute Sales.open?()
  end

  test "put/2 opens and closes when the product is openable" do
    assert Sales.openable?()

    assert :ok = Sales.put(true, "test")
    assert Sales.open?()

    assert %SalesState{open: true, changed_by: "test", changed_at: %DateTime{}} =
             Repo.get!(SalesState, 1)

    assert :ok = Sales.put(false, "test")
    refute Sales.open?()
  end

  test "stored open is not enough while a BRL price is unset" do
    Application.put_env(:fretmonk, Entitlements,
      prices: %{
        {:usd, :monthly} => 500,
        {:usd, :yearly} => 3900,
        {:brl, :monthly} => nil,
        {:brl, :yearly} => nil
      }
    )

    Sales.put(true, "test")

    refute Sales.openable?()
    refute Sales.open?()
    assert Repo.get!(SalesState, 1).open
  end

  test "stored open is not enough while cancelling does not exist in the product" do
    Application.put_env(:fretmonk, :cancel_in_product, false)
    Sales.put(true, "test")

    refute Sales.openable?()
    refute Sales.open?()
  end

  test "stored open is not enough while the seller is not named" do
    Application.put_env(:fretmonk, Entitlements,
      prices: Entitlements.prices(),
      seller: %{name: nil, identification: nil}
    )

    Sales.put(true, "test")
    refute Sales.openable?()
    refute Sales.open?()

    Application.put_env(:fretmonk, Entitlements,
      prices: Entitlements.prices(),
      seller: %{name: "  ", identification: "CNPJ 00.000.000/0001-00"}
    )

    refute Sales.openable?()

    Application.put_env(:fretmonk, Entitlements,
      prices: Entitlements.prices(),
      seller: %{name: "Fretmonk Test Ltda", identification: nil}
    )

    assert Sales.openable?()
    assert Sales.open?()
  end

  test "a missing row is closed" do
    Repo.delete_all(SalesState)
    refute Sales.open?()
  end

  test "the row cannot be anything but id 1" do
    assert_raise Ecto.ConstraintError, ~r/sales_state_singleton/, fn ->
      Repo.insert!(%SalesState{id: 2, open: false})
    end
  end
end
