defmodule GuitarRitualWeb.Plugs.ForceSSL do
  @moduledoc """
  Redirects unencrypted requests to HTTPS and sets HSTS (FR-006).

  A runtime wrapper over `Plug.SSL`: options are read on every request from
  `config :guitar_ritual, :force_ssl` (set in `config/runtime.exs` for prod,
  `nil` in dev/test), so the same build works behind a TLS-terminating proxy
  or with in-app TLS, and tests can exercise the production options.
  """
  @behaviour Plug

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, _opts) do
    case Application.get_env(:guitar_ritual, :force_ssl) do
      nil -> conn
      # Plug.SSL skips `localhost` by default; the product has no exempt host.
      opts -> Plug.SSL.call(conn, Plug.SSL.init(Keyword.put_new(opts, :exclude, [])))
    end
  end
end
