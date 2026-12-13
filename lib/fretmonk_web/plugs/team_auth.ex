defmodule FretmonkWeb.TeamAuth do
  @moduledoc """
  Authenticates `/team` requests by `Authorization: Bearer grt_…` (contracts/team-api.md).

  Sets `conn.assigns.team_identity`, or answers `401 {"error":"unauthorized"}` — the same body
  for a missing, malformed, unknown, revoked or expired token. Never reads the session, so a
  user's cookie grants nothing here. Responses are never cached.

  Option `:on_refused` (`{module, function}`) is called with `(conn, kind)` before the 401, where
  `kind` is `:missing_credential`, `:invalid_credential` or `:revoked_credential` (research
  R-03). Without it a refusal changes and records nothing.
  """
  import Plug.Conn

  alias Fretmonk.Templates

  @behaviour Plug

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, opts) do
    conn = put_resp_header(conn, "cache-control", "no-store")

    case Templates.identify(get_req_header(conn, "authorization")) do
      {:ok, identity} ->
        assign(conn, :team_identity, identity)

      {:error, kind} ->
        refused(conn, Keyword.get(opts, :on_refused), kind)
    end
  end

  defp refused(conn, {module, function}, kind) do
    conn |> then(&apply(module, function, [&1, kind])) |> unauthorized()
  end

  defp refused(conn, nil, _kind), do: unauthorized(conn)

  defp unauthorized(conn) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(401, ~s({"error":"unauthorized"}))
    |> halt()
  end
end
