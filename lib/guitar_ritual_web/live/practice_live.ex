defmodule GuitarRitualWeb.PracticeLive do
  @moduledoc "Placeholder screen of the Practice destination."
  use GuitarRitualWeb, :live_view

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.frame current_scope={@current_scope} current_destination={@current_destination}>
      <h1>{gettext("placeholder.practice.heading")}</h1>
      <p>{gettext("placeholder.coming_soon")}</p>
      <%!-- Reserved for the future practice engine hook. --%>
      <div id="practice-engine" phx-update="ignore"></div>
    </Layouts.frame>
    """
  end
end
