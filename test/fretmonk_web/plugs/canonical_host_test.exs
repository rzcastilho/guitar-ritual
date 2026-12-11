defmodule FretmonkWeb.Plugs.CanonicalHostTest do
  use FretmonkWeb.ConnCase, async: false

  alias FretmonkWeb.Plugs.CanonicalHost

  setup do
    previous = Application.get_env(:fretmonk, :canonical_host)
    on_exit(fn -> Application.put_env(:fretmonk, :canonical_host, previous) end)
    Application.put_env(:fretmonk, :canonical_host, "fretmonk.app")
    :ok
  end

  defp call(conn), do: CanonicalHost.call(conn, CanonicalHost.init([]))

  test "passes requests for the canonical host through" do
    conn = call(Plug.Test.conn(:get, "https://fretmonk.app/plan"))
    refute conn.halted
  end

  test "redirects GET on another host with 301, keeping path and query" do
    conn = call(Plug.Test.conn(:get, "https://www.fretmonk.com/terms?a=1"))

    assert conn.status == 301
    assert conn.halted
    assert get_resp_header(conn, "location") == ["https://fretmonk.app/terms?a=1"]
  end

  test "redirects HEAD with 301 and other methods with 307" do
    assert call(Plug.Test.conn(:head, "https://fretmonk.com/")).status == 301
    assert call(Plug.Test.conn(:post, "https://fretmonk.com/")).status == 307
  end

  test "never redirects /health" do
    conn = call(Plug.Test.conn(:get, "http://172.19.0.2/health"))
    refute conn.halted
  end

  test "does nothing when no canonical host is configured" do
    Application.put_env(:fretmonk, :canonical_host, nil)
    conn = call(Plug.Test.conn(:get, "https://fretmonk.com/"))
    refute conn.halted
  end
end
