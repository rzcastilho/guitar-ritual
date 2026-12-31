defmodule FretmonkWeb.UserAuth do
  @moduledoc """
  Plugs and LiveView hooks that tie a browser to its server-side session
  (R-07, R-08, contracts/http-routes.md "Pipelines").

  The cookie holds a random token under `"user_token"`; only its hash lives in
  the database, so signing out or expiring a session takes effect at once.
  """
  use FretmonkWeb, :verified_routes

  import Plug.Conn
  import Phoenix.Controller

  alias Fretmonk.{Accounts, Languages}
  alias FretmonkWeb.{Endpoint, ReturnTo}

  @token_key "user_token"
  @socket_key "live_socket_id"
  @visit_cookie "_fm_theme_visit"
  @name_step_path "/account/name"

  ## Plugs

  # Module-plug entry point, so the router pipelines can share the names of the
  # functions below: `plug FretmonkWeb.UserAuth, :require_authenticated`.
  def init(action) when action in [:redirect_if_authenticated, :require_authenticated], do: action

  def call(conn, :redirect_if_authenticated), do: redirect_if_authenticated(conn, [])
  def call(conn, :require_authenticated), do: require_authenticated(conn, [])

  @doc """
  Assigns `current_scope` (`nil` when signed out) from the session cookie.

  An email account that has not chosen its display name yet is not a visitor and not a full
  member either (spec 066, FR-019): `current_scope` stays `nil`, so every public page renders it
  as a visitor, and its scope is kept in `pending_name_scope` for the gate in
  `require_authenticated/2` and the JSON pipelines.

  A token that no longer resolves (revoked or expired) is removed from the cookie.
  """
  def fetch_current_scope(conn, _opts) do
    token = get_session(conn, @token_key)
    scope = Accounts.fetch_scope_by_token(token)

    conn =
      if token && is_nil(scope),
        do: conn |> delete_session(@token_key) |> delete_session(@socket_key),
        else: conn

    {current, pending} = split_pending(scope)

    conn
    |> assign(:current_scope, current)
    |> assign(:pending_name_scope, pending)
    |> consume_theme_visit(scope)
  end

  defp split_pending(%Accounts.Scope{user: user} = scope) do
    if Accounts.display_name_pending?(user), do: {nil, scope}, else: {scope, nil}
  end

  defp split_pending(nil), do: {nil, nil}

  @doc "Whether the request carries a live session, including an account still choosing its name."
  @spec signed_in?(Plug.Conn.t()) :: boolean()
  def signed_in?(conn),
    do: not is_nil(conn.assigns[:current_scope] || conn.assigns[:pending_name_scope])

  @doc """
  Sets the interface language of the request, after `fetch_current_scope`
  (contracts/language-resolution.md).

  Signed in: the account language, also kept in the session as `"locale"` so error pages
  that skip the pipelines use it. Signed out: the browser's `accept-language`, and any
  `"locale"` left in the session is dropped.
  """
  def put_locale(conn, _opts) do
    case conn.assigns[:current_scope] || conn.assigns[:pending_name_scope] do
      %Accounts.Scope{user: %{locale: locale}} ->
        put_account_locale(conn, locale)

      _signed_out ->
        code =
          conn
          |> get_req_header("accept-language")
          |> List.first()
          |> Languages.from_accept_language()

        conn
        |> FretmonkWeb.Plugs.Locale.put_locale(code)
        |> delete_session_locale()
    end
  end

  defp put_account_locale(conn, locale) do
    locale = if Languages.supported?(locale), do: locale, else: Languages.default()

    conn
    |> FretmonkWeb.Plugs.Locale.put_locale(locale)
    |> put_session_locale(locale)
  end

  defp put_session_locale(conn, locale) do
    if get_session(conn, "locale") == locale, do: conn, else: put_session(conn, "locale", locale)
  end

  defp delete_session_locale(conn) do
    if get_session(conn, "locale"), do: delete_session(conn, "locale"), else: conn
  end

  # The visit override (data-model.md § 3) carries an unsaved theme choice across one
  # full-document navigation. It is accepted only for the signed-in user it names, and the
  # response always deletes it.
  defp consume_theme_visit(conn, scope) do
    conn = fetch_cookies(conn)

    case conn.req_cookies[@visit_cookie] do
      nil ->
        conn

      value ->
        conn = delete_resp_cookie(conn, @visit_cookie)

        case theme_visit(value, scope) do
          {:ok, theme} -> assign(conn, :theme_override, theme)
          :error -> conn
        end
    end
  end

  defp theme_visit(value, %Accounts.Scope{user: %{id: id}}) when is_binary(value) do
    with [user_id, theme] <- String.split(value, ".", parts: 2),
         true <- user_id == to_string(id) do
      Accounts.parse_theme(theme)
    else
      _ -> :error
    end
  end

  defp theme_visit(_value, _scope), do: :error

  @doc "Sends a signed-in visitor to the Plan (an account still choosing its name goes on from there)."
  def redirect_if_authenticated(conn, _opts) do
    if signed_in?(conn),
      do: conn |> redirect(to: ~p"/plan") |> halt(),
      else: conn
  end

  @doc """
  Gates the internal frame: a signed-out visitor goes to the sign-in screen
  with the `:restricted` notice and, for GET requests, the path to come back to.

  Responses are never cached, so the back button cannot show an internal page
  after sign-out.
  """
  def require_authenticated(conn, _opts) do
    conn = put_no_store(conn, [])

    cond do
      conn.assigns[:current_scope] ->
        conn

      conn.assigns[:pending_name_scope] ->
        if conn.request_path == @name_step_path,
          do: conn,
          else: conn |> redirect(to: name_step_path(return_to_for(conn))) |> halt()

      true ->
        conn
        |> put_flash(:restricted, "restricted")
        |> redirect(to: sign_in_path(return_to_for(conn)))
        |> halt()
    end
  end

  @doc """
  For the JSON pipelines that resolve a scope: an account that has not chosen its display name
  yet answers `403 {"error":"name_required"}` (contracts/http-routes.md "Name gate"). The
  sign-in status answer is not gated.
  """
  def reject_pending_name(conn, _opts) do
    if conn.assigns[:pending_name_scope] && conn.request_path != "/auth/status" do
      conn
      |> put_status(:forbidden)
      |> json(%{error: "name_required"})
      |> halt()
    else
      conn
    end
  end

  @doc "Marks the response as never cacheable (shared by the gated pipelines)."
  def put_no_store(conn, _opts) do
    conn
    |> put_resp_header("cache-control", "no-store, private")
    |> put_resp_header("pragma", "no-cache")
  end

  defp return_to_for(%Plug.Conn{method: "GET"} = conn) do
    ReturnTo.sanitize(
      conn.request_path <> if(conn.query_string == "", do: "", else: "?" <> conn.query_string)
    )
  end

  defp return_to_for(_conn), do: nil

  defp name_step_path(nil), do: @name_step_path

  defp name_step_path(return_to),
    do: @name_step_path <> "?" <> URI.encode_query(return_to: return_to)

  defp sign_in_path(nil), do: ~p"/sign-in"
  defp sign_in_path(return_to), do: "/sign-in?" <> URI.encode_query(return_to: return_to)

  ## Signing in and out

  @doc """
  Creates the session of `user` and stores its token in a renewed cookie session.

  Returns `{:ok, conn}`; the caller decides what to render.
  """
  def log_in_user(conn, user) do
    with {:ok, token, _session} <- Accounts.create_session(user) do
      conn =
        conn
        |> configure_session(renew: true)
        |> put_session(@token_key, token)
        |> put_session(@socket_key, Accounts.live_socket_id(token))

      {:ok, conn}
    end
  end

  @doc """
  Ends this browser's session: deletes its row, disconnects its LiveViews and
  drops the cookie session. Other browsers keep their own sessions. Idempotent.
  """
  def log_out_user(conn) do
    conn
    |> end_session()
    |> redirect(to: ~p"/sign-in")
  end

  @doc """
  Deletes this browser's session row, disconnects its LiveViews and drops the cookie session,
  without answering. Shared by `log_out_user/1` and the owed sign-out of an offline device.
  Idempotent.
  """
  def end_session(conn) do
    if token = get_session(conn, @token_key) do
      Accounts.delete_session(token)
      Endpoint.broadcast(Accounts.live_socket_id(token), "disconnect", %{})
    end

    configure_session(conn, drop: true)
  end

  ## LiveView

  @doc """
  `on_mount(:require_authenticated)`: validates the session on every mount and
  reconnect, then on every client event, so a session revoked in another tab or
  expired while idle ends on the next interaction (no background timer).

  `on_mount(:mount_current_scope)`, for the pages a visitor may read (spec 059, R-09): a valid
  token behaves like `:require_authenticated`; a missing or revoked token does not redirect,
  `current_scope` is `nil`, the language is the request's, taken from `"visitor_locale"` (see
  `visitor_session/1`), and only the `current_path` hook is attached.

  `on_mount({:page_language, code})` runs after `:mount_current_scope` on an address that names
  a language (`/pt-BR/gallery/plans/...`, spec 061): the socket speaks `code` whatever the
  visitor's or account's language, the same contract as `FretmonkWeb.Plugs.PageLanguage`. It
  never writes the session or the account.
  """
  def on_mount(:require_authenticated, _params, session, socket) do
    token = session[@token_key]

    case Accounts.fetch_scope_by_token(token) do
      nil ->
        {:halt, restrict(socket, nil)}

      scope ->
        if name_pending?(scope) and socket.view != FretmonkWeb.DisplayNameLive,
          do: {:halt, Phoenix.LiveView.redirect(socket, to: name_step_path(nil))},
          else: {:cont, mount_scope(socket, scope, token, session)}
    end
  end

  def on_mount(:mount_current_scope, _params, session, socket) do
    token = session[@token_key]

    case Accounts.fetch_scope_by_token(token) do
      nil ->
        {:cont, mount_visitor(socket, session)}

      scope ->
        if name_pending?(scope),
          do: {:cont, mount_visitor(socket, session)},
          else: {:cont, mount_scope(socket, scope, token, session)}
    end
  end

  def on_mount({:page_language, code}, _params, session, socket) when is_binary(code) do
    locale = FretmonkWeb.Plugs.Locale.pseudo_locale(session) || code

    Gettext.put_locale(
      FretmonkWeb.Gettext,
      FretmonkWeb.Plugs.Locale.pseudo_locale(session) || Languages.gettext_locale(code)
    )

    {:cont,
     socket
     |> Phoenix.Component.assign(:locale, locale)
     |> Phoenix.Component.assign(:page_language, code)}
  end

  @doc """
  The LiveView session of the visitor pages (`live_session ... session: {UserAuth, :visitor_session, []}`):
  the request language, so the connected mount speaks the language of the dead render without
  a session cookie, and the client address the dead render resolved (`"client_address"`, spec 059
  FR-023), which the connected socket counts its navigations against.
  """
  @spec visitor_session(Plug.Conn.t()) :: %{required(String.t()) => String.t()}
  def visitor_session(%Plug.Conn{} = conn) do
    session = %{"client_address" => FretmonkWeb.ClientAddress.format(conn)}

    case conn.assigns[:locale] do
      code when is_binary(code) -> Map.put(session, "visitor_locale", code)
      _ -> session
    end
  end

  @doc """
  The LiveView session of a signed-in screen that counts a request against the client's place
  (`live_session ... session: {UserAuth, :client_session, []}`): only the client address the dead
  render resolved, which the connected socket cannot learn on its own behind a proxy (spec 067,
  the sign-in methods screen asks for links).
  """
  @spec client_session(Plug.Conn.t()) :: %{required(String.t()) => String.t()}
  def client_session(%Plug.Conn{} = conn),
    do: %{"client_address" => FretmonkWeb.ClientAddress.format(conn)}

  defp name_pending?(%Accounts.Scope{user: user}), do: Accounts.display_name_pending?(user)

  defp mount_scope(socket, scope, token, session) do
    socket
    |> Phoenix.Component.assign(:current_scope, scope)
    |> put_socket_locale(scope, session)
    |> Phoenix.LiveView.attach_hook(:current_path, :handle_params, &track_path/3)
    |> Phoenix.LiveView.attach_hook(:revalidate_session, :handle_event, fn _event,
                                                                           _params,
                                                                           socket ->
      revalidate(socket, token)
    end)
  end

  defp mount_visitor(socket, session) do
    code = session["visitor_locale"]
    code = if Languages.supported?(code), do: code, else: Languages.default()

    Gettext.put_locale(
      FretmonkWeb.Gettext,
      FretmonkWeb.Plugs.Locale.pseudo_locale(session) || Languages.gettext_locale(code)
    )

    socket
    |> Phoenix.Component.assign(:current_scope, nil)
    |> Phoenix.Component.assign(:locale, code)
    |> Phoenix.LiveView.attach_hook(:current_path, :handle_params, &track_path/3)
  end

  defp put_socket_locale(socket, %Accounts.Scope{user: %{locale: locale}}, session) do
    locale =
      FretmonkWeb.Plugs.Locale.pseudo_locale(session) ||
        if(Languages.supported?(locale), do: locale, else: Languages.default())

    Gettext.put_locale(
      FretmonkWeb.Gettext,
      if(Languages.supported?(locale), do: Languages.gettext_locale(locale), else: locale)
    )

    Phoenix.Component.assign(socket, :locale, locale)
  end

  defp track_path(_params, uri, socket) do
    %URI{path: path, query: query} = URI.parse(uri)

    {:cont,
     Phoenix.Component.assign(
       socket,
       :current_path,
       if(query, do: path <> "?" <> query, else: path)
     )}
  end

  defp revalidate(socket, token) do
    case Accounts.fetch_scope_by_token(token) do
      nil -> {:halt, restrict(socket, socket.assigns[:current_path])}
      _scope -> {:cont, socket}
    end
  end

  defp restrict(socket, current_path) do
    socket
    |> Phoenix.LiveView.put_flash(:restricted, "restricted")
    |> Phoenix.LiveView.redirect(to: sign_in_path(ReturnTo.sanitize(current_path)))
  end
end
