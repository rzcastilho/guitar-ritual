defmodule FretmonkWeb.PageController do
  use FretmonkWeb, :controller

  require Logger

  alias Fretmonk.{Entitlements, Gallery}
  alias Fretmonk.Billing.Sales
  alias Fretmonk.Languages
  alias FretmonkWeb.PublicPages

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
    |> assign(:bare_title, true)
    |> assign(:landing_plans, landing_plans())
    |> assign_sales()
    |> render_public_page(:landing, gettext("page_title.landing"))
  end

  # With sales open the page also shows Free and Pro and the four prices, read from the same places
  # as the plans page (FR-030); closed, it assigns nothing more and the page keeps 056's wording.
  defp assign_sales(conn) do
    if Sales.open?() do
      conn
      |> assign(:sales_open?, true)
      |> assign(:prices, Entitlements.prices())
      |> assign(:comparison, Entitlements.comparison())
      |> assign(:trial_days, Entitlements.trial_days())
    else
      assign(conn, :sales_open?, false)
    end
  end

  # The newest team plans in the language the page is rendered in. The landing page must always
  # render, so a failing read shows no cards and logs only the exception module (R-09).
  defp landing_plans do
    locale = Gettext.get_locale(FretmonkWeb.Gettext)

    language =
      Enum.find(Languages.all(), &(&1.gettext == locale)) || Languages.fetch!(Languages.default())

    Gallery.landing_plans(language.content)
  rescue
    exception ->
      Logger.warning("landing plans unavailable: #{inspect(exception.__struct__)}")
      []
  end

  # The popup flow needs the opener link to survive a hop to Google (R-03).
  def sign_in(conn, params), do: render_sign_in(conn, params, [])

  @doc """
  Renders the sign-in screen. `EmailSignInController` calls it to answer a refused request with
  this same template (spec 066, contracts/http-routes.md): `:email_value` keeps what was typed
  `:email_error` names the field error and `:email_throttled` (`{unit, count}`) the refusal of a
  limit, both shown in the alert region.
  """
  def render_sign_in(conn, params, opts) do
    conn
    |> put_view(html: FretmonkWeb.PageHTML)
    |> put_resp_header("cross-origin-opener-policy", "same-origin-allow-popups")
    |> put_resp_header("x-robots-tag", "noindex")
    |> assign(:return_to, FretmonkWeb.ReturnTo.sanitize(params["return_to"]))
    |> assign(:outcome, outcome(params["outcome"]))
    |> assign(:restricted?, Phoenix.Flash.get(conn.assigns.flash, :restricted) != nil)
    |> assign(:account_deleted, FretmonkWeb.AccountDeletion.notice_language(params["deleted"]))
    |> assign(:link_expired?, params["link"] == "expired")
    |> assign(:email_focus?, params["email"] == "focus" or params["link"] == "expired")
    |> assign(:email_value, Keyword.get(opts, :email_value, ""))
    |> assign(:email_error, Keyword.get(opts, :email_error))
    |> assign(:email_throttled, Keyword.get(opts, :email_throttled))
    |> render_page(:sign_in, gettext("page_title.sign_in"))
  end

  # `?outcome=` is the fallback when the popup ended up as a tab (R-03); nothing else is accepted.
  defp outcome("canceled"), do: :canceled
  defp outcome("failed"), do: :failed
  defp outcome(_), do: nil

  def terms(conn, _params), do: render_public_page(conn, :terms, gettext("page_title.terms"))

  def privacy(conn, _params),
    do: render_public_page(conn, :privacy, gettext("page_title.privacy"))

  # Self-contained document the service worker serves for navigations while offline.
  def offline(conn, _params) do
    conn
    |> put_root_layout(false)
    |> put_layout(false)
    |> put_resp_header("x-robots-tag", "noindex")
    |> render(:offline)
  end

  # The six indexable pages (landing, terms, privacy; English and Portuguese addresses) carry
  # the search and preview head tags; no other page assigns `:seo`.
  defp render_public_page(conn, page, title) do
    url_language = if conn.assigns[:page_language] == "pt-BR", do: "pt-BR", else: "en-US"
    seo = PublicPages.head(page, url_language, Gettext.get_locale(FretmonkWeb.Gettext))

    conn
    |> assign(:seo, seo)
    |> render_page(page, title)
  end

  defp render_page(conn, template, title) do
    conn
    |> assign(:page_title, title)
    |> render(template)
  end
end
