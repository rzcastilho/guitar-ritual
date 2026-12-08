defmodule GuitarRitualWeb.BoomController do
  @moduledoc false
  use GuitarRitualWeb, :controller

  def show(_conn, _params), do: raise("boom")
end

defmodule GuitarRitualWeb.BoomLive do
  @moduledoc false
  use GuitarRitualWeb, :live_view

  def mount(_params, _session, socket), do: {:ok, socket}

  def handle_event("boom", _params, _socket), do: raise("live boom")

  def render(assigns) do
    ~H"""
    <main id="boom"><button id="boom-button" phx-click="boom">x</button></main>
    """
  end
end
