defmodule FretmonkWeb.ProReminderOffController do
  @moduledoc """
  The stop link of the Pix reminder email (spec 070, contracts/http-routes.md § 5). `GET` shows a
  confirmation with a button and changes nothing, `POST` stops the reminders. Neither needs a
  session, neither shows account data, a token that matches nothing gets one neutral page, and
  Pro never changes. Both work whatever the sales state (FR-017).
  """
  use FretmonkWeb, :controller

  alias Fretmonk.Billing
  alias FretmonkWeb.Plugs.Locale

  plug :put_privacy_headers

  @doc "`GET`: the confirmation page in the account's language, or the neutral page."
  def show(conn, %{"token" => token}) do
    case Billing.pix_reminder_off_locale(token) do
      {:ok, locale} ->
        conn
        |> Locale.put_locale(locale)
        |> assign(:page_title, gettext("pro.reminders.off.title"))
        |> assign(:token, token)
        |> render(:show)

      :error ->
        invalid(conn)
    end
  end

  @doc "`POST`: stops the reminders and says so; the neutral page for a token that matches nothing."
  def update(conn, %{"token" => token}) do
    case Billing.turn_off_pix_reminders(token) do
      {:ok, locale} ->
        conn
        |> Locale.put_locale(locale)
        |> assign(:page_title, gettext("pro.reminders.off.done.title"))
        |> render(:done)

      :error ->
        invalid(conn)
    end
  end

  defp invalid(conn) do
    conn
    |> assign(:page_title, gettext("pro.reminders.off.invalid.title"))
    |> render(:invalid)
  end

  defp put_privacy_headers(conn, _opts) do
    conn
    |> put_resp_header("referrer-policy", "no-referrer")
    |> put_resp_header("x-robots-tag", "noindex")
    |> put_resp_header("cache-control", "no-store, private")
    |> put_resp_header("pragma", "no-cache")
  end
end
