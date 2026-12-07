defmodule GuitarRitualWeb.ErrorText do
  @moduledoc """
  Plain-text error rendering for routes that answer text (`/health`).

  The body carries only the HTTP status message, never error details.
  """

  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end
end
