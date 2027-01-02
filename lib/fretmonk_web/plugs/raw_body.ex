defmodule FretmonkWeb.Plugs.RawBody do
  @moduledoc """
  `Plug.Parsers` body reader that keeps the raw request body in `conn.assigns.raw_body` for the
  payment webhook path only (spec 070, R-05): the signature is computed over the exact bytes.
  Every other path is read as usual and keeps nothing. The body is never logged.
  """
  import Plug.Conn

  @path ["webhooks", "payments", "stripe"]

  @doc "Reads the body like `Plug.Conn.read_body/2`, keeping the bytes on the webhook path."
  @spec read_body(Plug.Conn.t(), keyword()) ::
          {:ok, binary(), Plug.Conn.t()} | {:more, binary(), Plug.Conn.t()} | {:error, term()}
  def read_body(%Plug.Conn{path_info: @path} = conn, opts) do
    case Plug.Conn.read_body(conn, opts) do
      {status, chunk, conn} when status in [:ok, :more] ->
        {status, chunk, assign(conn, :raw_body, (conn.assigns[:raw_body] || "") <> chunk)}

      {:error, _reason} = error ->
        error
    end
  end

  def read_body(conn, opts), do: Plug.Conn.read_body(conn, opts)
end
