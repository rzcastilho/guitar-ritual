defmodule FretmonkWeb.BoomController do
  @moduledoc false
  use FretmonkWeb, :controller

  def show(_conn, _params), do: raise("boom")
end

defmodule FretmonkWeb.BoomLive do
  @moduledoc false
  use FretmonkWeb, :live_view

  def mount(_params, _session, socket), do: {:ok, socket}

  def handle_event("boom", _params, _socket), do: raise("live boom")

  def render(assigns) do
    ~H"""
    <main id="boom"><button id="boom-button" phx-click="boom">x</button></main>
    """
  end
end
