defmodule GuitarRitualWeb.ErrorJSON do
  @moduledoc """
  JSON error rendering for machine-facing routes (`/practice/facts`, e.g. a CSRF mismatch).

  The body carries only the HTTP status message, never error details.
  """

  def render("400.json", %{reason: %Plug.Parsers.ParseError{}}), do: %{error: "malformed_json"}

  def render(template, _assigns) do
    %{status: Phoenix.Controller.status_message_from_template(template)}
  end
end
