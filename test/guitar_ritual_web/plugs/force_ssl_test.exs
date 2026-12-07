defmodule GuitarRitualWeb.Plugs.ForceSSLTest do
  use GuitarRitualWeb.ConnCase, async: false

  alias GuitarRitualWeb.Plugs.ForceSSL

  setup do
    previous = Application.get_env(:guitar_ritual, :force_ssl)
    on_exit(fn -> Application.put_env(:guitar_ritual, :force_ssl, previous) end)
    :ok
  end

  defp configure(opts) do
    Application.put_env(
      :guitar_ritual,
      :force_ssl,
      Keyword.merge([hsts: true, host: "example.test", rewrite_on: []], opts)
    )
  end

  defp call(conn), do: ForceSSL.call(conn, ForceSSL.init([]))

  defp plain(method, path), do: Plug.Test.conn(method, path)

  test "redirects plain-HTTP GET with 301 to the same path and query" do
    configure([])
    conn = call(plain(:get, "/terms?a=1"))

    assert conn.status == 301
    assert conn.halted
    assert get_resp_header(conn, "location") == ["https://example.test/terms?a=1"]
    assert conn.resp_body in [nil, ""]
  end

  test "does not exempt localhost" do
    configure([])
    conn = call(Plug.Test.conn(:get, "http://localhost/terms"))
    assert conn.status == 301
  end

  test "redirects HEAD with 301" do
    configure([])
    conn = call(plain(:head, "/privacy"))
    assert conn.status == 301
    assert get_resp_header(conn, "location") == ["https://example.test/privacy"]
  end

  test "redirects non-GET with 307" do
    configure([])
    conn = call(plain(:post, "/"))
    assert conn.status == 307
  end

  test "HTTPS responses carry HSTS" do
    configure([])
    conn = %{plain(:get, "/") | scheme: :https} |> call()

    refute conn.halted
    assert get_resp_header(conn, "strict-transport-security") == ["max-age=31536000"]
  end

  test "X-Forwarded-Proto is honoured only when trusted" do
    configure(rewrite_on: [:x_forwarded_proto])

    conn = plain(:get, "/") |> put_req_header("x-forwarded-proto", "https") |> call()
    refute conn.halted
    assert get_resp_header(conn, "strict-transport-security") != []

    configure(rewrite_on: [])
    conn = plain(:get, "/") |> put_req_header("x-forwarded-proto", "https") |> call()
    assert conn.status == 301
  end

  test "does nothing when force_ssl is not configured" do
    Application.put_env(:guitar_ritual, :force_ssl, nil)
    conn = call(plain(:get, "/"))
    refute conn.halted
    assert get_resp_header(conn, "strict-transport-security") == []
  end
end
