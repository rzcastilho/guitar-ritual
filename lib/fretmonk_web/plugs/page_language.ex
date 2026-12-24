defmodule FretmonkWeb.Plugs.PageLanguage do
  @moduledoc """
  Forces the response language of a public page whose address names a language (`/pt-BR*`).

  Runs after the `:browser` pipeline, so the session and account language handling stays as
  it is; only this response changes language. It never writes the session or the account
  (specs/055-make-fretmonk-app-indexable-by/research.md R-01).
  """
  import Plug.Conn

  alias FretmonkWeb.Plugs.Locale

  def init(language) when is_binary(language), do: language

  def call(conn, language) do
    conn
    |> Locale.put_locale(language)
    |> assign(:page_language, language)
  end
end
