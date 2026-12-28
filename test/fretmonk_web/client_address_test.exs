defmodule FretmonkWeb.ClientAddressTest do
  @moduledoc """
  Where the client address of a plan opening comes from (spec 059, US6, FR-023): the peer
  address, or the one configured header; never `X-Forwarded-For`.
  """
  use ExUnit.Case, async: false

  import Plug.Conn

  alias FretmonkWeb.ClientAddress

  @peer {198, 51, 100, 7}

  setup do
    previous = Application.get_env(:fretmonk, :client_ip_header)
    on_exit(fn -> Application.put_env(:fretmonk, :client_ip_header, previous) end)
    Application.put_env(:fretmonk, :client_ip_header, nil)
    %{conn: %{Plug.Test.conn(:get, "/") | remote_ip: @peer}}
  end

  describe "from_conn/1" do
    test "is the peer address by default", %{conn: conn} do
      assert ClientAddress.from_conn(conn) == @peer
    end

    test "ignores every header while none is configured", %{conn: conn} do
      conn = conn |> put_req_header("fly-client-ip", "203.0.113.9")
      assert ClientAddress.from_conn(conn) == @peer
    end

    test "the configured header wins, IPv4 and IPv6", %{conn: conn} do
      Application.put_env(:fretmonk, :client_ip_header, "fly-client-ip")

      assert conn |> put_req_header("fly-client-ip", "203.0.113.9") |> ClientAddress.from_conn() ==
               {203, 0, 113, 9}

      assert conn |> put_req_header("fly-client-ip", "2001:db8::1") |> ClientAddress.from_conn() ==
               {0x2001, 0xDB8, 0, 0, 0, 0, 0, 1}
    end

    test "an absent or malformed header falls back to the peer address", %{conn: conn} do
      Application.put_env(:fretmonk, :client_ip_header, "fly-client-ip")

      assert ClientAddress.from_conn(conn) == @peer

      for value <- ["not-an-address", "", "203.0.113.9, 198.51.100.1", "999.1.1.1"] do
        assert conn |> put_req_header("fly-client-ip", value) |> ClientAddress.from_conn() ==
                 @peer
      end
    end

    test "X-Forwarded-For is never read", %{conn: conn} do
      conn = put_req_header(conn, "x-forwarded-for", "203.0.113.9")
      assert ClientAddress.from_conn(conn) == @peer

      Application.put_env(:fretmonk, :client_ip_header, "fly-client-ip")
      assert ClientAddress.from_conn(conn) == @peer
    end
  end

  describe "format/1 and from_connect_info/2" do
    test "the session carries the resolved address as a string", %{conn: conn} do
      assert ClientAddress.format(conn) == "198.51.100.7"
      assert FretmonkWeb.UserAuth.visitor_session(conn)["client_address"] == "198.51.100.7"
    end

    test "the connected socket uses the signed session address" do
      session = %{"client_address" => "203.0.113.9"}
      assert ClientAddress.from_connect_info(session, %{address: @peer}) == {203, 0, 113, 9}
    end

    test "without a usable session address it uses the socket's peer address" do
      assert ClientAddress.from_connect_info(%{}, %{address: @peer}) == @peer

      assert ClientAddress.from_connect_info(%{"client_address" => "x"}, %{address: @peer}) ==
               @peer

      assert ClientAddress.from_connect_info(%{}, nil) == nil
    end
  end
end
