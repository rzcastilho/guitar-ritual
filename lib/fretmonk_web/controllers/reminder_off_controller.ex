defmodule FretmonkWeb.ReminderOffController do
  @moduledoc """
  Turns reminders off from the personal link of an email (spec 063, contracts/http-routes.md
  §§ 2–3). Both routes work with no session, never sign anybody in and never show account data:
  the page names neither the address nor a plan, and a link that matches nothing gets one neutral
  answer whatever the reason (FR-026…FR-030).
  """
  use FretmonkWeb, :controller

  alias Fretmonk.Reminders
  alias FretmonkWeb.Plugs.Locale

  plug :put_privacy_headers when action == :show

  @doc "`GET`: the confirmation page in the account's language, or the neutral page."
  def show(conn, %{"token" => token}) do
    case Reminders.turn_off_by_token(token) do
      {:ok, locale} ->
        conn
        |> Locale.put_locale(locale)
        |> assign(:page_title, gettext("reminders.off.title"))
        |> render(:show)

      :error ->
        conn
        |> assign(:page_title, gettext("reminders.off.invalid.title"))
        |> render(:invalid)
    end
  end

  @doc "`POST` (RFC 8058 one click): same effect, always an empty `200` (no account oracle)."
  def one_click(conn, %{"token" => token}) do
    _ = Reminders.turn_off_by_token(token)

    conn
    |> put_resp_header("cache-control", "no-store, private")
    |> send_resp(200, "")
  end

  defp put_privacy_headers(conn, _opts) do
    conn
    |> put_resp_header("referrer-policy", "no-referrer")
    |> put_resp_header("x-robots-tag", "noindex")
    |> put_resp_header("cache-control", "no-store, private")
    |> put_resp_header("pragma", "no-cache")
  end
end
