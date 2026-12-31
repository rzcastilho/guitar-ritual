defmodule FretmonkWeb.EmailLinkController do
  @moduledoc """
  Opens a sign-in link (spec 066, contracts/http-routes.md `/auth/email/open`).

  A signed-in browser is sent on without using the link (FR-018). A link opened in the browser
  that asked for it is used at once and signs that browser in (FR-015, FR-020); when its address
  belongs to a Google account it signs nobody in and offers "Continue with Google" (FR-021).
  Any other browser is shown a confirmation page and uses the link only when its button is pressed
  (`POST /auth/email/open`): loading the page reads the link without using it (FR-016).
  """
  use FretmonkWeb, :controller

  require Logger

  alias Fretmonk.Accounts
  alias Fretmonk.Accounts.EmailSignIn
  alias FretmonkWeb.{EmailSignInSession, ReturnTo, UserAuth}

  @name_step "/account/name"

  @default_destination "/plan"

  plug :put_privacy_headers

  @doc "`GET /auth/email/open?token=…`."
  def open(conn, %{"token" => token}) when is_binary(token) do
    with false <- UserAuth.signed_in?(conn),
         {:ok, link} <- EmailSignIn.peek(token) do
      if EmailSignInSession.same_device?(conn, link.device_hash) do
        use_link(conn, token)
      else
        confirm_page(conn, token)
      end
    else
      true -> signed_in_redirect(conn, token)
      :error -> expired(conn)
    end
  end

  # A missing, empty or non-text token is a dead link like any other (FR-017).
  def open(conn, _params), do: expired(conn)

  @doc "`POST /auth/email/open`: the button of the confirmation page uses the link here."
  def confirm(conn, %{"token" => token}) when is_binary(token) do
    if UserAuth.signed_in?(conn), do: signed_in_redirect(conn, token), else: use_link(conn, token)
  end

  def confirm(conn, _params), do: expired(conn)

  # The link was asked for from another browser: nothing is consumed and no account is looked up
  # until this one is confirmed (FR-016). The page shows neither the address nor a name.
  defp confirm_page(conn, token) do
    conn
    |> assign(:page_title, gettext("page_title.sign_in_link_confirm"))
    |> assign(:token, token)
    |> put_view(FretmonkWeb.EmailLinkHTML)
    |> render(:confirm)
  end

  # Shared by `open` (same device) and `confirm`: uses the link and answers for the account.
  defp use_link(conn, token) do
    case EmailSignIn.consume(token, conn.assigns[:locale]) do
      {:signed_in, user, return_to} ->
        case UserAuth.log_in_user(conn, user) do
          {:ok, conn} ->
            Logger.info("sign_in", event: "sign_in", outcome: "success", user_id: user.id)

            conn
            |> EmailSignInSession.drop()
            |> redirect(to: destination(user, return_to))

          {:error, _reason} ->
            account_error(conn)
        end

      {:created, user, return_to} ->
        sign_in_new(conn, user, return_to)

      {:google_account, return_to} ->
        google_account(conn, return_to)

      {:error, :account_error} ->
        account_error(conn)

      _other ->
        expired(conn)
    end
  end

  # Used, expired, replaced, malformed and invented links all get this one page (FR-017): it never
  # says which reason applies and shows no address.
  defp expired(conn) do
    conn
    |> assign(:page_title, gettext("page_title.sign_in_link_expired"))
    |> put_view(FretmonkWeb.EmailLinkHTML)
    |> render(:expired)
  end

  # The address belongs to a Google account: nothing was created and nobody is signed in (FR-021).
  # The page offers the normal Google flow with the same destination (R-12).
  defp google_account(conn, return_to) do
    conn
    |> put_resp_header("cross-origin-opener-policy", "same-origin-allow-popups")
    |> assign(:page_title, gettext("page_title.sign_in_google_account"))
    |> assign(:return_to, ReturnTo.sanitize(return_to))
    |> put_view(FretmonkWeb.EmailLinkHTML)
    |> render(:google_account)
  end

  # A new account is signed in at once and goes to the display name step (FR-019).
  defp sign_in_new(conn, user, return_to) do
    case UserAuth.log_in_user(conn, user) do
      {:ok, conn} ->
        Logger.info("sign_in", event: "sign_in", outcome: "success", user_id: user.id)

        conn
        |> EmailSignInSession.drop()
        |> redirect(to: destination(user, return_to))

      {:error, _reason} ->
        account_error(conn)
    end
  end

  # An account whose name is still pending goes to the name step, carrying the destination.
  defp destination(user, return_to) do
    return_to = ReturnTo.sanitize(return_to)

    cond do
      Accounts.display_name_pending?(user) and return_to ->
        @name_step <> "?" <> URI.encode_query(return_to: return_to)

      Accounts.display_name_pending?(user) ->
        @name_step

      true ->
        return_to || @default_destination
    end
  end

  defp signed_in_redirect(conn, token) do
    destination =
      case EmailSignIn.peek(token) do
        {:ok, %{return_to: return_to}} -> ReturnTo.sanitize(return_to)
        :error -> nil
      end

    redirect(conn, to: destination || @default_destination)
  end

  defp account_error(conn) do
    Logger.warning("sign_in", event: "sign_in", outcome: "account_error")

    conn
    |> put_view(FretmonkWeb.EmailSignInHTML)
    |> render(:failed)
  end

  defp put_privacy_headers(conn, _opts) do
    conn
    |> UserAuth.put_no_store([])
    |> put_resp_header("referrer-policy", "no-referrer")
    |> put_resp_header("x-robots-tag", "noindex")
  end
end
