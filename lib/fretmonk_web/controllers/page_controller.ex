defmodule FretmonkWeb.PageController do
  use FretmonkWeb, :controller

  # The public landing page for signed-out visitors (017); signed-in ones never reach it.
  # Old `/?return_to=…` links are forwarded to the sign-in screen; `outcome` is ignored here.
  def landing(conn, %{"return_to" => return_to}) do
    case FretmonkWeb.ReturnTo.sanitize(return_to) do
      nil -> redirect(conn, to: ~p"/sign-in")
      safe -> redirect(conn, to: ~p"/sign-in?#{[return_to: safe]}")
    end
  end

  def landing(conn, _params) do
    conn
    |> assign(:body_class, "landing")
    |> render_page(:landing, gettext("page_title.landing"))
  end

  # The popup flow needs the opener link to survive a hop to Google (R-03).
  def sign_in(conn, params) do
    conn
    |> put_resp_header("cross-origin-opener-policy", "same-origin-allow-popups")
    |> assign(:return_to, FretmonkWeb.ReturnTo.sanitize(params["return_to"]))
    |> assign(:outcome, outcome(params["outcome"]))
    |> assign(:restricted?, Phoenix.Flash.get(conn.assigns.flash, :restricted) != nil)
    |> assign(:account_deleted, account_deleted(conn.assigns.flash))
    |> render_page(:sign_in, gettext("page_title.sign_in"))
  end

  # The language the account was deleted in, from the one-time flash; unsupported values give none.
  defp account_deleted(flash) do
    code = Phoenix.Flash.get(flash, :account_deleted)
    if is_binary(code) and Fretmonk.Languages.supported?(code), do: code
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
