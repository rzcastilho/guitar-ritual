defmodule GuitarRitualWeb.FrameHooks do
  @moduledoc """
  `on_mount` hook of the internal frame: assigns the current menu destination,
  the page title and a per-LiveView correlation id (used by error reporting), and
  handles the `theme:set` event of the account menu for every screen.
  """
  import Phoenix.Component, only: [assign: 3]

  require Logger

  alias GuitarRitual.Accounts
  alias GuitarRitualWeb.Navigation

  def on_mount(:default, _params, _session, socket) do
    destination = Navigation.for_live_view(socket.view)

    socket =
      socket
      |> assign(:current_destination, destination && destination.id)
      |> assign(:page_title, destination && Navigation.title(destination))
      |> assign(:correlation_id, correlation_id())
      |> Phoenix.LiveView.attach_hook(:theme_set, :handle_event, &handle_event/3)

    {:cont, socket}
  end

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

  defp handle_event(_event, _params, socket), do: {:cont, socket}

  defp correlation_id, do: Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)
end
