defmodule FretmonkWeb.Plugs.CanonicalHost do
  @moduledoc """
  Redirects requests for any other host to the canonical host (`PHX_HOST`).

  The app works on a single host only: the LiveView socket accepts that origin
  alone and Google sign-in returns to it. Alternate domains (e.g. `www.` or a
  second TLD) are therefore sent there with `301` for GET/HEAD and `307` for
  other methods, keeping path and query.

  The host is read on every request from `config :fretmonk, :canonical_host`
  (set in `config/runtime.exs` when `CANONICAL_HOST_REDIRECT=true`, `nil`
  otherwise). `/health` is never redirected: platform health checks reach the
  machine by its private address.
  """
  @behaviour Plug

  import Plug.Conn

  @exempt_paths ["/health"]

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    case Application.get_env(:fretmonk, :canonical_host) do
      nil -> conn
      host when host == conn.host -> conn
      host -> if conn.request_path in @exempt_paths, do: conn, else: redirect(conn, host)
    end
  end

  defp redirect(conn, host) do
    query = if conn.query_string == "", do: "", else: "?" <> conn.query_string
    status = if conn.method in ~w(GET HEAD), do: 301, else: 307

    conn
    |> put_resp_header("location", "https://" <> host <> conn.request_path <> query)
    |> send_resp(status, "")
    |> halt()
  end
end
