defmodule FretmonkWeb.Plugs.BodyLimit do
  @moduledoc """
  Refuses a request whose declared body is larger than `:max` bytes with `413`.

  The endpoint parses bodies before the router runs, so this bounds what a machine-facing route
  accepts from a caller it does not trust yet.
  """
  import Plug.Conn

  def init(opts), do: Keyword.fetch!(opts, :max)

  def call(conn, max) do
    case get_req_header(conn, "content-length") do
      [length] when is_binary(length) ->
        if too_large?(length, max), do: conn |> send_resp(413, "") |> halt(), else: conn

      _no_length ->
        conn
    end
  end

  defp too_large?(length, max) do
    case Integer.parse(length) do
      {size, ""} -> size > max
      _malformed -> false
    end
  end
end
