defmodule Fretmonk.EntitlementsPricesTest do
  # Changes the application environment, so it cannot run beside other tests.
  use ExUnit.Case, async: false

  alias Fretmonk.Entitlements

  setup do
    previous = Application.get_env(:fretmonk, Entitlements)
    on_exit(fn -> Application.put_env(:fretmonk, Entitlements, previous) end)
    :ok
  end

  defp put_prices(prices), do: Application.put_env(:fretmonk, Entitlements, prices: prices)

  test "an unset BRL price is :unset and the prices are not all set" do
    put_prices(%{
      {:usd, :monthly} => 500,
      {:usd, :yearly} => 3900,
      {:brl, :monthly} => nil,
      {:brl, :yearly} => nil
    })

    assert Entitlements.price(:brl, :monthly) == :unset
    assert Entitlements.price(:brl, :yearly) == :unset
    assert Entitlements.price(:usd, :monthly) == {:ok, 500}
    refute Entitlements.prices_set?()
  end

  test "a missing key counts as unset" do
    put_prices(%{{:usd, :monthly} => 500})

    assert Entitlements.price(:usd, :yearly) == :unset
    refute Entitlements.prices_set?()
    assert Map.keys(Entitlements.prices()) |> length() == 4
  end

  test "a zero or negative price is unset" do
    put_prices(%{
      {:usd, :monthly} => 0,
      {:usd, :yearly} => -1,
      {:brl, :monthly} => 1990,
      {:brl, :yearly} => 14_900
    })

    assert Entitlements.price(:usd, :monthly) == :unset
    assert Entitlements.price(:usd, :yearly) == :unset
    refute Entitlements.prices_set?()
  end
end
