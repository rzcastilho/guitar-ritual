defmodule GuitarRitualWeb.ExercisesLive do
  @moduledoc "Placeholder screen of the Exercises destination."
  use GuitarRitualWeb, :live_view

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.frame current_scope={@current_scope} current_destination={@current_destination}>
      <h1>{gettext("placeholder.exercises.heading")}</h1>
      <p>{gettext("placeholder.coming_soon")}</p>
    </Layouts.frame>
    """
  end
end
