defmodule FretmonkWeb.ClientAddress do
  @moduledoc """
  The address of the client of a request, for the plan-page rate limit (spec 059, FR-023,
  contracts/http-routes.md "Client address").

  By default it is the peer address. When `:client_ip_header` is configured (`CLIENT_IP_HEADER`,
  e.g. `fly-client-ip` behind Fly.io's proxy), that one header wins if it holds a valid address.
  `X-Forwarded-For` is never read: a client can write anything in it.
  """
  import Plug.Conn

  @doc "The client address of `conn`."
  @spec from_conn(Plug.Conn.t()) :: :inet.ip_address()
  def from_conn(%Plug.Conn{} = conn) do
    from_header(conn, Application.get_env(:fretmonk, :client_ip_header)) || conn.remote_ip
  end

  @doc "The address the dead render stored in the LiveView session, as a string."
  @spec format(Plug.Conn.t()) :: String.t()
  def format(%Plug.Conn{} = conn), do: conn |> from_conn() |> :inet.ntoa() |> List.to_string()

  @doc """
  The address of a connected socket: the signed session's `"client_address"`, which the client
  cannot set, or the peer address of the socket when the session holds none.
  """
  @spec from_connect_info(map(), map() | nil) :: :inet.ip_address() | nil
  def from_connect_info(session, peer_data) do
    parse(session["client_address"]) || peer_address(peer_data)
  end

  defp from_header(_conn, header) when header in [nil, ""], do: nil

  defp from_header(conn, header) do
    case get_req_header(conn, String.downcase(header)) do
      [value] -> parse(value)
      _ -> nil
    end
  end

  defp peer_address(%{address: address}), do: address
  defp peer_address(_peer_data), do: nil

  defp parse(value) when is_binary(value) do
    case :inet.parse_address(String.to_charlist(String.trim(value))) do
      {:ok, address} -> address
      _ -> nil
    end
  end

  defp parse(_value), do: nil
end
