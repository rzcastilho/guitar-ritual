defmodule GuitarRitualWeb.TeamAuth do
  @moduledoc """
  Authenticates `/team` requests by `Authorization: Bearer grt_…` (contracts/team-api.md).

  Sets `conn.assigns.team_identity`, or answers `401 {"error":"unauthorized"}` — the same body
  for a missing, malformed, unknown, revoked or expired token. Never reads the session, so a
  user's cookie grants nothing here. Responses are never cached.
  """
  import Plug.Conn

  alias GuitarRitual.Templates

  @behaviour Plug

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    conn = put_resp_header(conn, "cache-control", "no-store")

    with ["Bearer " <> token] <- get_req_header(conn, "authorization"),
         {:ok, identity} <- Templates.authenticate(token) do
      assign(conn, :team_identity, identity)
    else
      _ -> unauthorized(conn)
    end
  end

  defp unauthorized(conn) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(401, ~s({"error":"unauthorized"}))
    |> halt()
  end
end
