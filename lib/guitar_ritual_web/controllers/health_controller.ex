defmodule GuitarRitualWeb.HealthController do
  use GuitarRitualWeb, :controller

  def show(conn, _params) do
    {status, body} =
      case GuitarRitual.Health.check() do
        :up -> {200, "up"}
        :down -> {503, "down"}
      end

    conn
    |> put_resp_header("cache-control", "no-store")
    |> put_resp_content_type("text/plain")
    |> send_resp(status, body)
  end
end
