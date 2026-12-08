defmodule GuitarRitualWeb.PageController do
  use GuitarRitualWeb, :controller

  # The popup flow needs the opener link to survive a hop to Google (R-03).
  def sign_in(conn, params) do
    conn
    |> put_resp_header("cross-origin-opener-policy", "same-origin-allow-popups")
    |> assign(:return_to, GuitarRitualWeb.ReturnTo.sanitize(params["return_to"]))
    |> assign(:outcome, outcome(params["outcome"]))
    |> assign(:restricted?, Phoenix.Flash.get(conn.assigns.flash, :restricted) != nil)
    |> render_page(:sign_in, gettext("page_title.sign_in"))
  end

  # `?outcome=` is the fallback when the popup ended up as a tab (R-03); nothing else is accepted.
  defp outcome("canceled"), do: :canceled
  defp outcome("failed"), do: :failed
  defp outcome(_), do: nil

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
