defmodule GuitarRitualWeb.FrameHooks do
  @moduledoc """
  `on_mount` hook of the internal frame: assigns the current menu destination,
  the page title and a per-LiveView correlation id (used by error reporting).
  """
  import Phoenix.Component, only: [assign: 3]

  alias GuitarRitualWeb.Navigation

  def on_mount(:default, _params, _session, socket) do
    destination = Navigation.for_live_view(socket.view)

    socket =
      socket
      |> assign(:current_destination, destination && destination.id)
      |> assign(:page_title, destination && Navigation.title(destination))
      |> assign(:correlation_id, correlation_id())

    {:cont, socket}
  end

  defp correlation_id, do: Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)
end
