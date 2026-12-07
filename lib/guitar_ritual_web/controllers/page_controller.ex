defmodule GuitarRitualWeb.PageController do
  use GuitarRitualWeb, :controller

  def sign_in(conn, _params), do: render_page(conn, :sign_in, gettext("page_title.sign_in"))
  def terms(conn, _params), do: render_page(conn, :terms, gettext("page_title.terms"))
  def privacy(conn, _params), do: render_page(conn, :privacy, gettext("page_title.privacy"))

  # Self-contained document the service worker serves for navigations while offline.
  def offline(conn, _params) do
    conn
    |> put_root_layout(false)
    |> put_layout(false)
    |> put_resp_header("x-robots-tag", "noindex")
    |> render(:offline)
  end

  defp render_page(conn, template, title) do
    conn
    |> assign(:page_title, title)
    |> render(template)
  end
end
