defmodule GuitarRitualWeb.PlanLive do
  @moduledoc "Placeholder screen of the Plan destination."
  use GuitarRitualWeb, :live_view

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.frame current_scope={@current_scope} current_destination={@current_destination}>
      <h1>{gettext("placeholder.plan.heading")}</h1>
      <p>{gettext("placeholder.coming_soon")}</p>
    </Layouts.frame>
    """
  end
end
