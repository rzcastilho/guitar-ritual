defmodule FretmonkWeb.FrameHooks do
  @moduledoc """
  `on_mount` hook of the internal frame: assigns the current menu destination,
  the page title and a per-LiveView correlation id (used by error reporting), and
  handles the account menu's `theme:set`, `language:set` and `session_end_animation:set` events and the
  first-sign-in welcome's `welcome:seen` event for every screen. With a `nil` scope (a visitor on
  a public plan page) those events are ignored.
  """
  import Phoenix.Component, only: [assign: 3]

  require Logger

  alias Fretmonk.Accounts
  alias Fretmonk.Languages
  alias FretmonkWeb.Navigation

  def on_mount(:default, _params, _session, socket) do
    destination = Navigation.for_live_view(socket.view)

    socket =
      socket
      |> assign(:current_destination, destination && destination.id)
      |> assign(:page_title, destination && Navigation.title(destination))
      |> assign(:correlation_id, correlation_id())
      |> Phoenix.LiveView.attach_hook(:frame_events, :handle_event, &handle_event/3)

    {:cont, socket}
  end

  # A visitor (spec 059, `current_scope: nil`) has no account to act on: the account-menu events
  # are answered as refused and change nothing.
  @account_events ["theme:set", "language:set", "session_end_animation:set", "welcome:seen"]

  defp handle_event(event, params, %{assigns: %{current_scope: nil}} = socket)
       when event in @account_events,
       do: {:halt, %{ok: false, seq: params["seq"]}, socket}

  # `theme:set` (contracts/live-events.md): the owner is always the scope's user.
  defp handle_event("theme:set", params, socket) do
    seq = params["seq"]

    case Accounts.update_theme(socket.assigns.current_scope, params["theme"]) do
      {:ok, user} ->
        scope = %{socket.assigns.current_scope | user: user}
        reply = %{ok: true, theme: Atom.to_string(Accounts.theme(user)), seq: seq}
        {:halt, reply, assign(socket, :current_scope, scope)}

      {:error, reason} ->
        if reason == :db_error do
          Logger.error("theme_save_failed", user_id: socket.assigns.current_scope.user.id)
        end

        {:halt, %{ok: false, seq: seq}, socket}
    end
  end

  # `language:set` (contracts/live-events.md): the owner is always the scope's user.
  defp handle_event("language:set", params, socket) do
    seq = params["seq"]
    user = socket.assigns.current_scope.user

    case params["language"] do
      code when code == user.locale ->
        if Languages.supported?(code),
          do: {:halt, %{ok: true, language: code, seq: seq}, socket},
          else: {:halt, %{ok: false, seq: seq}, socket}

      code ->
        case Accounts.update_locale(socket.assigns.current_scope, code) do
          {:ok, updated} ->
            Gettext.put_locale(FretmonkWeb.Gettext, Languages.gettext_locale(updated.locale))
            scope = %{socket.assigns.current_scope | user: updated}
            reply = %{ok: true, language: updated.locale, seq: seq}

            {:halt, reply,
             socket |> assign(:current_scope, scope) |> assign(:locale, updated.locale)}

          {:error, reason} ->
            if reason == :db_error, do: Logger.error("locale_save_failed", user_id: user.id)
            {:halt, %{ok: false, seq: seq}, socket}
        end
    end
  end

  # `welcome:seen` (026): sent when the welcome starts, so a reload does not replay it. The
  # scope is left as it is: the welcome element is client-owned and leaves on its own, and the
  # next mount reads the stored value.
  defp handle_event("welcome:seen", _params, socket) do
    case Accounts.mark_welcomed(socket.assigns.current_scope) do
      :ok ->
        :ok

      {:error, _} ->
        Logger.error("welcome_save_failed", user_id: socket.assigns.current_scope.user.id)
    end

    {:halt, %{ok: true}, socket}
  end

  # `session_end_animation:set` (026): the account menu's switch for the session-end mark.
  defp handle_event("session_end_animation:set", params, socket) do
    seq = params["seq"]

    case Accounts.update_session_end_animation(socket.assigns.current_scope, params["enabled"]) do
      {:ok, user} ->
        scope = %{socket.assigns.current_scope | user: user}
        reply = %{ok: true, enabled: user.animate_session_end, seq: seq}
        {:halt, reply, assign(socket, :current_scope, scope)}

      {:error, reason} ->
        if reason == :db_error do
          Logger.error("session_end_animation_save_failed",
            user_id: socket.assigns.current_scope.user.id
          )
        end

        {:halt, %{ok: false, seq: seq}, socket}
    end
  end

  defp handle_event(_event, _params, socket), do: {:cont, socket}

  defp correlation_id, do: Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)
end
