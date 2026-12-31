defmodule FretmonkWeb.EmailSignInSessionTest do
  use ExUnit.Case, async: true

  import Plug.Test, only: [init_test_session: 2]
  import Plug.Conn

  alias FretmonkWeb.EmailSignInSession

  defp conn, do: init_test_session(Plug.Test.conn(:get, "/"), %{})

  test "the browser that asked is the same device for the saved hash" do
    nonce = EmailSignInSession.new_nonce()
    conn = EmailSignInSession.put_request(conn(), "ana@example.com", nonce)

    assert EmailSignInSession.same_device?(conn, EmailSignInSession.device_hash(nonce))
    assert EmailSignInSession.requested_address(conn) == "ana@example.com"
  end

  test "another browser, or another nonce, is not the same device" do
    nonce = EmailSignInSession.new_nonce()
    hash = EmailSignInSession.device_hash(nonce)

    refute EmailSignInSession.same_device?(conn(), hash)

    other =
      EmailSignInSession.put_request(conn(), "ana@example.com", EmailSignInSession.new_nonce())

    refute EmailSignInSession.same_device?(other, hash)
    refute EmailSignInSession.same_device?(other, nil)
  end

  test "a nonce older than 15 minutes is ignored" do
    nonce = EmailSignInSession.new_nonce()

    conn =
      conn()
      |> put_session("email_link_device", %{
        "nonce" => Base.encode64(nonce),
        "at" => System.os_time(:second) - 15 * 60
      })

    refute EmailSignInSession.same_device?(conn, EmailSignInSession.device_hash(nonce))
  end

  test "drop/1 removes both keys" do
    nonce = EmailSignInSession.new_nonce()

    conn =
      conn()
      |> EmailSignInSession.put_request("ana@example.com", nonce)
      |> EmailSignInSession.drop()

    assert EmailSignInSession.requested_address(conn) == nil
    refute EmailSignInSession.same_device?(conn, EmailSignInSession.device_hash(nonce))
  end
end
