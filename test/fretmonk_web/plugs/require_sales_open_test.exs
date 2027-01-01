defmodule FretmonkWeb.Plugs.RequireSalesOpenTest do
  # Reads and writes the sales switch and the application environment.
  use FretmonkWeb.ConnCase, async: false

  alias Fretmonk.Billing.Sales
  alias FretmonkWeb.Plugs.RequireSalesOpen
  alias FretmonkWeb.SalesClosedError

  setup do
    cancel = Application.get_env(:fretmonk, :cancel_in_product)
    on_exit(fn -> Application.put_env(:fretmonk, :cancel_in_product, cancel) end)
    :ok
  end

  test "closed sales raise the 404 error before any session is read", %{conn: conn} do
    refute Sales.open?()

    error = assert_raise SalesClosedError, fn -> RequireSalesOpen.call(conn, []) end

    assert Plug.Exception.status(error) == 404
  end

  test "the status is the one of an unknown address" do
    assert Plug.Exception.status(%SalesClosedError{}) ==
             Plug.Exception.status(%Phoenix.Router.NoRouteError{
               conn: build_conn(),
               router: FretmonkWeb.Router
             })
  end

  test "open sales let the request through unchanged", %{conn: conn} do
    Sales.put(true, "test")

    assert RequireSalesOpen.call(conn, []) == conn
  end

  test "stored open with cancelling missing is still closed", %{conn: conn} do
    Sales.put(true, "test")
    Application.put_env(:fretmonk, :cancel_in_product, false)

    assert_raise SalesClosedError, fn -> RequireSalesOpen.call(conn, []) end
  end
end
