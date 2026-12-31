defmodule FretmonkWeb.EmailSignInController do
  @moduledoc """
  Asks for a sign-in link and shows the "check your email" screen (spec 066,
  contracts/http-routes.md). The answer never depends on the address: it is the same screen for
  an address with an account, one held by Google and one with none (FR-006).
  """
  use FretmonkWeb, :controller

  alias Fretmonk.Accounts.EmailSignIn
  alias FretmonkWeb.{EmailSignInSession, ReturnTo}

  plug :put_no_store

  @doc "`POST /sign-in/email`: queues the message and sends the browser to the sent screen."
  def create(conn, %{"resend" => "true"} = params) do
    case EmailSignInSession.requested_address(conn) do
      nil -> see_other(conn, ~p"/sign-in?email=focus")
      address -> request(conn, address, get_session(conn, "email_return_to"), params)
    end
  end

  def create(conn, %{"email" => address} = params) do
    request(conn, address, params["return_to"], params)
  end

  # No usable `email` field (missing, or not a string): the same field error as a malformed one.
  def create(conn, params), do: invalid_address(conn, "", params)

  defp request(conn, address, return_to, params) do
    nonce = EmailSignInSession.new_nonce()

    opts = [
      return_to: return_to,
      locale: conn.assigns[:locale],
      place: FretmonkWeb.ClientAddress.format(conn),
      device_hash: EmailSignInSession.device_hash(nonce)
    ]

    case EmailSignIn.request_link(address, opts) do
      {:ok, :queued} ->
        conn
        |> EmailSignInSession.put_request(address_key(address), nonce)
        |> put_return_to(return_to)
        |> see_other(~p"/sign-in/email/sent")

      {:error, :invalid_address} ->
        invalid_address(conn, address, params)

      {:error, {:throttled, seconds}} ->
        throttled(conn, address, return_to, params, EmailSignIn.wait_text_parts(seconds))
    end
  end

  # `429`: nothing was written. A resend answers on the sent screen, a first request on the
  # sign-in screen with what was typed; the notice is the same for every address (FR-025, FR-026).
  defp throttled(conn, _address, return_to, %{"resend" => "true"}, wait) do
    conn
    |> put_status(429)
    |> assign(:return_to, ReturnTo.sanitize(return_to))
    |> render_sent(wait)
  end

  defp throttled(conn, address, _return_to, params, wait) do
    value = if is_binary(address) and String.valid?(address), do: address, else: ""

    conn
    |> put_status(429)
    |> FretmonkWeb.PageController.render_sign_in(params,
      email_value: String.slice(value, 0, 300),
      email_throttled: wait
    )
  end

  # `422`: the sign-in screen again with the field error and what was typed. The error goes to
  # the `role="alert"` region; focus stays where it is (FR-005, spec clarify: format first).
  defp invalid_address(conn, address, params) do
    value = if is_binary(address) and String.valid?(address), do: address, else: ""

    conn
    |> put_status(422)
    |> FretmonkWeb.PageController.render_sign_in(params,
      email_value: String.slice(value, 0, 300),
      email_error: :invalid_address
    )
  end

  # The sent screen keeps the destination for "Use another address" and "Send again".
  defp put_return_to(conn, return_to) do
    case ReturnTo.sanitize(return_to) do
      nil -> delete_session(conn, "email_return_to")
      safe -> put_session(conn, "email_return_to", safe)
    end
  end

  defp address_key(address), do: address |> String.trim() |> String.downcase()

  @doc "`GET /sign-in/email/sent`: the neutral confirmation, with no address on the page."
  def sent(conn, _params) do
    case EmailSignInSession.requested_address(conn) do
      nil ->
        see_other(conn, ~p"/sign-in")

      _address ->
        conn
        |> assign(:return_to, get_session(conn, "email_return_to"))
        |> render_sent(nil)
    end
  end

  # `email_throttled` is `{unit, count}` after a refused "Send again"; the button counts down the
  # rest of the 60-second rule from the time of the last accepted request.
  defp render_sent(conn, email_throttled) do
    conn
    |> assign(:email_throttled, email_throttled)
    |> assign(
      :wait_seconds,
      EmailSignInSession.resend_wait(conn, EmailSignIn.resend_after_seconds())
    )
    |> assign(:page_title, gettext("page_title.sign_in_email_sent"))
    |> put_resp_header("x-robots-tag", "noindex")
    |> render(:sent)
  end

  defp see_other(conn, path), do: conn |> put_status(303) |> redirect(to: path)

  defp put_no_store(conn, _opts), do: FretmonkWeb.UserAuth.put_no_store(conn, [])
end
