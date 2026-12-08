defmodule GuitarRitualWeb.HealthControllerTest do
  use GuitarRitualWeb.ConnCase, async: false

  defmodule Failing do
    def ping, do: :error
  end

  defmodule Slow do
    def ping do
      Process.sleep(10_000)
      :ok
    end
  end

  setup do
    previous = Application.get_env(:guitar_ritual, :health_checker)
    on_exit(fn -> Application.put_env(:guitar_ritual, :health_checker, previous) end)
    :ok
  end

  defp assert_headers(conn) do
    assert get_resp_header(conn, "cache-control") == ["no-store"]
    assert [content_type] = get_resp_header(conn, "content-type")
    assert content_type =~ "text/plain"
  end

  test "200 up", %{conn: conn} do
    conn = get(conn, "/health")
    assert response(conn, 200) == "up"
    assert_headers(conn)
  end

  test "503 down when the checker fails", %{conn: conn} do
    Application.put_env(:guitar_ritual, :health_checker, Failing)
    conn = get(conn, "/health")
    assert response(conn, 503) == "down"
    assert_headers(conn)
  end

  test "503 down in under 5 s when the checker is slow", %{conn: conn} do
    Application.put_env(:guitar_ritual, :health_checker, Slow)
    {micros, conn} = :timer.tc(fn -> get(conn, "/health") end)
    assert response(conn, 503) == "down"
    assert micros < 5_000_000
  end

  test "HEAD has no body", %{conn: conn} do
    conn = head(conn, "/health")
    assert response(conn, 200) == ""
    assert_headers(conn)
  end
end
