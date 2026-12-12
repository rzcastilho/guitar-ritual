defmodule FretmonkWeb.Plugs.Locale do
  @moduledoc """
  Sets the interface language of the request (contracts/language-resolution.md).

  Runs in the endpoint, so error pages that never reach a router pipeline are also
  translated: a supported session `"locale"` wins, else the `accept-language` header.
  `FretmonkWeb.UserAuth.put_locale/2` later replaces it with the account language.
  """
  import Plug.Conn

  alias Fretmonk.Languages

  def init(opts), do: opts

  def call(conn, _opts) do
    conn = fetch_session(conn)
    put_locale(conn, resolve(conn))
  end

  @doc "Makes `code` the language of the process and of `conn.assigns.locale`."
  def put_locale(conn, code) do
    case pseudo_locale(get_session(conn)) do
      nil ->
        Gettext.put_locale(FretmonkWeb.Gettext, Languages.gettext_locale(code))
        assign(conn, :locale, code)

      pseudo ->
        Gettext.put_locale(FretmonkWeb.Gettext, pseudo)
        assign(conn, :locale, pseudo)
    end
  end

  # Test builds only: session "pseudo_locale" names a Gettext locale with no catalog, so
  # tests can tell a catalog text from hard-coded text (contracts/language-resolution.md).
  if Application.compile_env(:fretmonk, :test_routes, false) do
    @doc false
    def pseudo_locale(session), do: session["pseudo_locale"]
  else
    @doc false
    def pseudo_locale(_session), do: Enum.at([nil], 0)
  end

  defp resolve(conn) do
    session_locale = get_session(conn, "locale")

    if Languages.supported?(session_locale) do
      session_locale
    else
      conn
      |> get_req_header("accept-language")
      |> List.first()
      |> Languages.from_accept_language()
    end
  end
end
